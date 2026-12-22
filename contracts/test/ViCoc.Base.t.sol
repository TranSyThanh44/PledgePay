// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {ViCoc} from "../ViCoc.sol";
import {MockERC20} from "../test-helpers/MockERC20.sol";

abstract contract ViCocTestBase is Test {
    ViCoc internal vc;
    MockERC20 internal usdc;

    address internal buyer = makeAddr("buyer");
    address internal seller = makeAddr("seller");
    address internal arbiter = makeAddr("arbiter");
    address internal other = makeAddr("other");

    uint256 internal constant AMOUNT = 100e6;
    uint256 internal constant BUYER_FUNDS = 1_000_000e6;
    uint32 internal constant SHIP_W = 1 days;
    uint32 internal constant CONF_W = 3 days;

    event EscrowConfigured(address indexed usdc, address indexed arbiter);
    event DealCreated(
        uint256 indexed id,
        address indexed buyer,
        address indexed seller,
        uint256 amount,
        uint32 shipWindow,
        uint32 confirmWindow,
        string note
    );
    event DealShipped(uint256 indexed id, uint48 shippedAt);
    event DealCompleted(uint256 indexed id, address indexed seller, uint256 amount);
    event DealRefunded(uint256 indexed id, address indexed buyer, uint256 amount);
    event DisputeOpened(uint256 indexed id, uint48 disputedAt);
    event DisputeResolved(
        uint256 indexed id, address indexed resolver, uint256 sellerAmount, uint256 buyerAmount, bool expired
    );
    event PayoutDeferred(uint256 indexed id, address indexed account, uint256 amount);
    event Claimed(uint256 indexed id, address indexed account, uint256 amount);

    function setUp() public virtual {
        usdc = new MockERC20("Mock USDC", "mUSDC", 6);
        vc = new ViCoc(address(usdc), arbiter);
        usdc.mint(buyer, BUYER_FUNDS);
        vm.prank(buyer);
        usdc.approve(address(vc), type(uint256).max);
    }

    function _createAmt(uint256 amount) internal returns (uint256 id) {
        vm.prank(buyer);
        id = vc.createDeal(seller, amount, SHIP_W, CONF_W, "note");
    }

    function _create() internal returns (uint256) {
        return _createAmt(AMOUNT);
    }

    function _ship(uint256 id) internal {
        vm.prank(seller);
        vc.markShipped(id);
    }

    function _shipped() internal returns (uint256 id) {
        id = _create();
        _ship(id);
    }

    function _disputed() internal returns (uint256 id) {
        id = _shipped();
        vm.prank(buyer);
        vc.openDispute(id);
    }

    function _status(uint256 id) internal view returns (ViCoc.Status) {
        return vc.getDeal(id).status;
    }
}
