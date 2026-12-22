// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title ViCoc
 * @notice Small-trade USDC escrow for buyer/seller transactions on Arc Testnet.
 * @dev Uses only the supplied ERC-20 interface, never native gas-token payments.
 *      Amounts use USDC's six-decimal base units. The constructor must be supplied
 *      the correct USDC token address; token metadata is not queried or enforced.
 *      The immutable arbiter can allocate funds only while a deal is Disputed.
 *      No owner, fees, upgrade path, pause mechanism, or administrative withdrawal.
 */
contract ViCoc is ReentrancyGuard {
    using SafeERC20 for IERC20;

    /// @notice Lifecycle state; None denotes an ID that has never been created.
    enum Status {
        None,
        Funded,
        Shipped,
        Completed,
        Refunded,
        Disputed,
        Resolved
    }

    /// @notice Deal terms, participants, timestamps in seconds, and current state.
    /// @dev A note is public, limited by UTF-8 byte length, and must not contain secrets.
    struct Deal {
        address buyer;
        address seller;
        uint128 amount;
        uint48 createdAt;
        uint48 shippedAt;
        uint48 disputedAt;
        uint32 shipWindow;
        uint32 confirmWindow;
        Status status;
        string note;
    }

    /// @notice Minimum deposit: 0.01 USDC in six-decimal base units.
    uint256 public constant MIN_AMOUNT = 10_000;
    /// @notice Minimum duration of either participant-selected window.
    uint32 public constant MIN_WINDOW = 1 hours;
    /// @notice Maximum duration of either participant-selected window.
    uint32 public constant MAX_WINDOW = 30 days;
    /// @notice Time after dispute creation when either party may invoke the fallback.
    uint256 public constant DISPUTE_TIMEOUT = 30 days;
    /// @notice Maximum note size in bytes, not Unicode characters.
    uint256 public constant MAX_NOTE_BYTES = 140;

    /// @notice Immutable ERC-20 USDC token used for every deposit and payout.
    IERC20 public immutable usdc;
    /// @notice Immutable dispute arbiter; has no authority over undisputed deals.
    address public immutable arbiter;
    /// @notice Next deal ID to allocate. IDs start at one.
    uint256 public nextDealId = 1;
    /// @notice Deal storage; use getDeal for an existence-checked struct result.
    mapping(uint256 => Deal) public deals;
    /// @notice Both buyer and seller are indexed once for each created deal.
    mapping(address => uint256[]) public userDealIds;
    /// @notice Unclaimed dispute allocations and deferred payouts in USDC base units, indexed by deal ID and party.
    mapping(uint256 => mapping(address => uint256)) public claimable;

    error ZeroAddress();
    error InvalidSeller();
    error InvalidAmount();
    error InvalidWindow();
    error NoteTooLong();
    error DealNotFound();
    error NotBuyer();
    error NotSeller();
    error NotArbiter();
    error NotParticipant();
    error WrongStatus(Status actual);
    error TooEarly(uint256 eligibleAt);
    /// @notice Shipping is not allowed at or after closedAt.
    error TooLate(uint256 closedAt);
    /// @notice The caller has no remaining dispute allocation or deferred payout to withdraw.
    error NothingToClaim();
    error DisputeWindowClosed(uint256 closedAt);
    error TransferAmountMismatch();

    /// @notice Emitted once at construction to identify the immutable configuration.
    event EscrowConfigured(address indexed usdc, address indexed arbiter);
    /// @notice A new deal was funded; this also records both user-index additions.
    event DealCreated(
        uint256 indexed id,
        address indexed buyer,
        address indexed seller,
        uint256 amount,
        uint32 shipWindow,
        uint32 confirmWindow,
        string note
    );
    /// @notice The seller marked a funded deal shipped and started its confirmation window.
    event DealShipped(uint256 indexed id, uint48 shippedAt);
    /// @notice The full amount was allocated to the seller by confirmation or timeout.
    event DealCompleted(uint256 indexed id, address indexed seller, uint256 amount);
    /// @notice The full amount was allocated back to the buyer.
    event DealRefunded(uint256 indexed id, address indexed buyer, uint256 amount);
    /// @notice The buyer opened a dispute, freezing automatic release.
    event DisputeOpened(uint256 indexed id, uint48 disputedAt);
    /// @notice A disputed deal was allocated by the arbiter or the timeout fallback.
    /// @dev Both allocations are credited for independent withdrawal through claim.
    /// @param resolver Caller that selected or triggered the split.
    /// @param expired True only for the permissioned-to-participants timeout fallback.
    event DisputeResolved(
        uint256 indexed id,
        address indexed resolver,
        uint256 sellerAmount,
        uint256 buyerAmount,
        bool expired
    );

    /// @notice A failed completion or refund payout was credited for later withdrawal through claim.
    /// @param id Completed or refunded deal ID.
    /// @param account Party entitled to the deferred payout.
    /// @param amount Amount deferred in USDC base units.
    event PayoutDeferred(uint256 indexed id, address indexed account, uint256 amount);

    /// @notice A party withdrew its dispute allocation or deferred payout for a terminal deal.
    /// @param id Completed, refunded, or resolved deal ID.
    /// @param account Party receiving its own allocation or deferred payout.
    /// @param amount Amount withdrawn in USDC base units.
    event Claimed(uint256 indexed id, address indexed account, uint256 amount);

    /// @param usdc_ ERC-20 USDC address on the target network, not a native-token sentinel.
    /// @param arbiter_ Address authorized to allocate funds in disputed deals.
    constructor(address usdc_, address arbiter_) {
        if (usdc_ == address(0) || arbiter_ == address(0)) revert ZeroAddress();
        usdc = IERC20(usdc_);
        arbiter = arbiter_;
        emit EscrowConfigured(usdc_, arbiter_);
    }

    /**
     * @notice Fund a new deal as its buyer. Approve this contract for amount first.
     * @param seller Counterparty, which must be nonzero and different from the buyer.
     * @param amount Deposit in six-decimal USDC base units, at least MIN_AMOUNT.
     * @param shipWindow Seconds from creation before an unshipped deal is refundable.
     * @param confirmWindow Seconds from shipping before the seller may claim payment.
     * @param note Public description, at most MAX_NOTE_BYTES bytes.
     * @return id Newly allocated ID.
     * @dev Requires an exact incoming balance increase, rejecting transfer-fee deposits.
     *      Any failed or inexact transfer rolls back all deal and index changes.
     */
    function createDeal(
        address seller,
        uint256 amount,
        uint32 shipWindow,
        uint32 confirmWindow,
        string calldata note
    ) external nonReentrant returns (uint256 id) {
        if (seller == address(0)) revert ZeroAddress();
        if (seller == msg.sender) revert InvalidSeller();
        if (amount < MIN_AMOUNT || amount > type(uint128).max) revert InvalidAmount();
        if (
            shipWindow < MIN_WINDOW || shipWindow > MAX_WINDOW
                || confirmWindow < MIN_WINDOW || confirmWindow > MAX_WINDOW
        ) revert InvalidWindow();
        if (bytes(note).length > MAX_NOTE_BYTES) revert NoteTooLong();

        uint256 balanceBefore = usdc.balanceOf(address(this));
        id = nextDealId++;
        deals[id] = Deal({
            buyer: msg.sender,
            seller: seller,
            amount: uint128(amount),
            createdAt: uint48(block.timestamp),
            shippedAt: 0,
            disputedAt: 0,
            shipWindow: shipWindow,
            confirmWindow: confirmWindow,
            status: Status.Funded,
            note: note
        });
        userDealIds[msg.sender].push(id);
        userDealIds[seller].push(id);
        emit DealCreated(id, msg.sender, seller, amount, shipWindow, confirmWindow, note);

        usdc.safeTransferFrom(msg.sender, address(this), amount);
        uint256 balanceAfter = usdc.balanceOf(address(this));
        if (balanceAfter < balanceBefore || balanceAfter - balanceBefore != amount) {
            revert TransferAmountMismatch();
        }
    }

    /// @notice Seller marks a Funded deal shipped strictly before its shipping deadline.
    /// @dev Reverts TooLate at or after createdAt + shipWindow, when refundExpired is eligible.
    function markShipped(uint256 id) external nonReentrant {
        Deal storage deal = _getDeal(id);
        if (msg.sender != deal.seller) revert NotSeller();
        if (deal.status != Status.Funded) revert WrongStatus(deal.status);
        uint256 closedAt = uint256(deal.createdAt) + deal.shipWindow;
        if (block.timestamp >= closedAt) revert TooLate(closedAt);
        deal.shippedAt = uint48(block.timestamp);
        deal.status = Status.Shipped;
        emit DealShipped(id, deal.shippedAt);
    }

    /// @notice Buyer releases the full amount, whether or not shipping was recorded.
    /// @dev Completes the deal even if payout fails; the seller may claim the deferred amount later.
    function confirmReceived(uint256 id) external nonReentrant {
        Deal storage deal = _getDeal(id);
        if (msg.sender != deal.buyer) revert NotBuyer();
        if (deal.status != Status.Funded && deal.status != Status.Shipped) {
            revert WrongStatus(deal.status);
        }
        _complete(id, deal);
    }

    /// @notice Seller claims a Shipped deal at or after the confirmation deadline.
    /// @dev Completes the deal even if payout fails; the seller may claim the deferred amount later.
    function claimAfterWindow(uint256 id) external nonReentrant {
        Deal storage deal = _getDeal(id);
        if (msg.sender != deal.seller) revert NotSeller();
        if (deal.status != Status.Shipped) revert WrongStatus(deal.status);
        uint256 eligibleAt = uint256(deal.shippedAt) + deal.confirmWindow;
        if (block.timestamp < eligibleAt) revert TooEarly(eligibleAt);
        _complete(id, deal);
    }

    /// @notice Buyer recovers a still-Funded deal at or after its shipping deadline.
    /// @dev Finalizes the refund even if payout fails; the buyer may claim the deferred amount later.
    function refundExpired(uint256 id) external nonReentrant {
        Deal storage deal = _getDeal(id);
        if (msg.sender != deal.buyer) revert NotBuyer();
        if (deal.status != Status.Funded) revert WrongStatus(deal.status);
        uint256 eligibleAt = uint256(deal.createdAt) + deal.shipWindow;
        if (block.timestamp < eligibleAt) revert TooEarly(eligibleAt);
        _refund(id, deal);
    }

    /// @notice Seller voluntarily refunds a Funded, Shipped, or Disputed deal in full.
    /// @dev Finalizes the refund even if payout fails; the buyer may claim the deferred amount later.
    function sellerRefund(uint256 id) external nonReentrant {
        Deal storage deal = _getDeal(id);
        if (msg.sender != deal.seller) revert NotSeller();
        if (
            deal.status != Status.Funded && deal.status != Status.Shipped
                && deal.status != Status.Disputed
        ) revert WrongStatus(deal.status);
        _refund(id, deal);
    }

    /// @notice Buyer freezes a Shipped deal strictly before its confirmation deadline.
    function openDispute(uint256 id) external nonReentrant {
        Deal storage deal = _getDeal(id);
        if (msg.sender != deal.buyer) revert NotBuyer();
        if (deal.status != Status.Shipped) revert WrongStatus(deal.status);
        uint256 closedAt = uint256(deal.shippedAt) + deal.confirmWindow;
        if (block.timestamp >= closedAt) revert DisputeWindowClosed(closedAt);
        deal.disputedAt = uint48(block.timestamp);
        deal.status = Status.Disputed;
        emit DisputeOpened(id, deal.disputedAt);
    }

    /// @notice Arbiter allocates a Disputed deal; any remainder goes to its buyer.
    /// @param id Existing disputed deal ID.
    /// @param sellerAmount Seller's share in USDC base units, from zero to the deposit.
    /// @dev The arbiter can still resolve after timeout unless another resolution wins first.
    ///      Sets status to Resolved and credits both parties for independent claims; no transfer occurs.
    function resolveDispute(uint256 id, uint256 sellerAmount) external nonReentrant {
        if (msg.sender != arbiter) revert NotArbiter();
        Deal storage deal = _getDeal(id);
        if (deal.status != Status.Disputed) revert WrongStatus(deal.status);
        if (sellerAmount > deal.amount) revert InvalidAmount();
        _resolve(id, deal, sellerAmount, false);
    }

    /// @notice Either party resolves after 30 days of dispute: 50/50, buyer gets odd unit.
    /// @dev Sets status to Resolved and credits independent claims without transferring tokens.
    function resolveExpiredDispute(uint256 id) external nonReentrant {
        Deal storage deal = _getDeal(id);
        if (msg.sender != deal.buyer && msg.sender != deal.seller) revert NotParticipant();
        if (deal.status != Status.Disputed) revert WrongStatus(deal.status);
        uint256 eligibleAt = uint256(deal.disputedAt) + DISPUTE_TIMEOUT;
        if (block.timestamp < eligibleAt) revert TooEarly(eligibleAt);
        _resolve(id, deal, uint256(deal.amount) / 2, true);
    }

    /// @notice Withdraw your own dispute allocation or deferred completion or refund payout.
    /// @param id Existing Completed, Refunded, or Resolved deal ID where the caller is a participant.
    /// @dev Reverts WrongStatus for other states and NothingToClaim for a zero balance.
    ///      Clears the balance before transfer; a failed transfer restores only this claim
    ///      and cannot block the other party's claim. The terminal status remains unchanged.
    function claim(uint256 id) external nonReentrant {
        Deal storage deal = _getDeal(id);
        if (msg.sender != deal.buyer && msg.sender != deal.seller) revert NotParticipant();
        if (
            deal.status != Status.Completed && deal.status != Status.Refunded
                && deal.status != Status.Resolved
        ) revert WrongStatus(deal.status);
        uint256 amount = claimable[id][msg.sender];
        if (amount == 0) revert NothingToClaim();
        claimable[id][msg.sender] = 0;
        usdc.safeTransfer(msg.sender, amount);
        emit Claimed(id, msg.sender, amount);
    }

    /// @notice Return every field of an existing deal; revert DealNotFound otherwise.
    function getDeal(uint256 id) external view returns (Deal memory) {
        return _getDeal(id);
    }

    /// @notice Return all IDs where user is the buyer or seller, in creation order.
    /// @dev Returns an unpaginated array; indexed public access is also available.
    function getUserDealIds(address user) external view returns (uint256[] memory) {
        return userDealIds[user];
    }

    /// @dev Resolve a deal storage reference and reject nonexistent IDs.
    function _getDeal(uint256 id) private view returns (Deal storage deal) {
        deal = deals[id];
        if (deal.status == Status.None) revert DealNotFound();
    }

    /// @dev Call only from guarded entry points after authorization and status checks.
    ///      Sets Completed and emits before attempting payout; false or revert credits a later claim.
    function _complete(uint256 id, Deal storage deal) private {
        deal.status = Status.Completed;
        emit DealCompleted(id, deal.seller, deal.amount);
        try usdc.transfer(deal.seller, deal.amount) returns (bool ok) {
            if (!ok) {
                claimable[id][deal.seller] += deal.amount;
                emit PayoutDeferred(id, deal.seller, deal.amount);
            }
        } catch {
            claimable[id][deal.seller] += deal.amount;
            emit PayoutDeferred(id, deal.seller, deal.amount);
        }
    }

    /// @dev Call only from guarded entry points after authorization and status checks.
    ///      Sets Refunded and emits before attempting payout; false or revert credits a later claim.
    function _refund(uint256 id, Deal storage deal) private {
        deal.status = Status.Refunded;
        emit DealRefunded(id, deal.buyer, deal.amount);
        try usdc.transfer(deal.buyer, deal.amount) returns (bool ok) {
            if (!ok) {
                claimable[id][deal.buyer] += deal.amount;
                emit PayoutDeferred(id, deal.buyer, deal.amount);
            }
        } catch {
            claimable[id][deal.buyer] += deal.amount;
            emit PayoutDeferred(id, deal.buyer, deal.amount);
        }
    }

    /// @dev Finalizes dispute allocations without transfers; each party claims independently.
    function _resolve(uint256 id, Deal storage deal, uint256 sellerAmount, bool expired) private {
        uint256 buyerAmount = uint256(deal.amount) - sellerAmount;
        deal.status = Status.Resolved;
        claimable[id][deal.seller] = sellerAmount;
        claimable[id][deal.buyer] = buyerAmount;
        emit DisputeResolved(id, msg.sender, sellerAmount, buyerAmount, expired);
    }
}
