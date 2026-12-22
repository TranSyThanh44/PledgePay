// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {ViCoc} from "../ViCoc.sol";
import {MockERC20} from "../test-helpers/MockERC20.sol";

/// @dev Drives bounded random actions across three actors. Reverts are swallowed so the
///      fuzzer explores deep state; the invariants are checked after every call.
contract ViCocHandler is Test {
    ViCoc public vc;
    MockERC20 public usdc;
    address public arbiter;
    address[3] public actors;

    constructor(ViCoc vc_, MockERC20 usdc_, address arbiter_, address[3] memory actors_) {
        vc = vc_;
        usdc = usdc_;
        arbiter = arbiter_;
        actors = actors_;
    }

    function _id(uint256 seed) internal view returns (uint256) {
        uint256 n = vc.nextDealId() - 1;
        if (n == 0) return 0;
        return bound(seed, 1, n);
    }

    function create(uint256 bi, uint256 si, uint256 amount, uint256 ship, uint256 conf) external {
        address b = actors[bi % 3];
        address s = actors[(bi % 3 + 1 + (si % 2)) % 3];
        amount = bound(amount, vc.MIN_AMOUNT(), 1_000e6);
        ship = bound(ship, 1 hours, 30 days);
        conf = bound(conf, 1 hours, 30 days);
        usdc.mint(b, amount);
        vm.startPrank(b);
        usdc.approve(address(vc), amount);
        try vc.createDeal(s, amount, uint32(ship), uint32(conf), "n") {} catch {}
        vm.stopPrank();
    }

    function ship(uint256 seed) external {
        uint256 id = _id(seed);
        if (id == 0) return;
        vm.prank(vc.getDeal(id).seller);
        try vc.markShipped(id) {} catch {}
    }

    function confirm(uint256 seed) external {
        uint256 id = _id(seed);
        if (id == 0) return;
        vm.prank(vc.getDeal(id).buyer);
        try vc.confirmReceived(id) {} catch {}
    }

    function claimAfterWindow(uint256 seed) external {
        uint256 id = _id(seed);
        if (id == 0) return;
        vm.prank(vc.getDeal(id).seller);
        try vc.claimAfterWindow(id) {} catch {}
    }

    function refundExpired(uint256 seed) external {
        uint256 id = _id(seed);
        if (id == 0) return;
        vm.prank(vc.getDeal(id).buyer);
        try vc.refundExpired(id) {} catch {}
    }

    function sellerRefund(uint256 seed) external {
        uint256 id = _id(seed);
        if (id == 0) return;
        vm.prank(vc.getDeal(id).seller);
        try vc.sellerRefund(id) {} catch {}
    }

    function openDispute(uint256 seed) external {
        uint256 id = _id(seed);
        if (id == 0) return;
        vm.prank(vc.getDeal(id).buyer);
        try vc.openDispute(id) {} catch {}
    }

    function resolve(uint256 seed, uint256 split) external {
        uint256 id = _id(seed);
        if (id == 0) return;
        split = bound(split, 0, vc.getDeal(id).amount);
        vm.prank(arbiter);
        try vc.resolveDispute(id, split) {} catch {}
    }

    function resolveExpired(uint256 seed, bool bySeller) external {
        uint256 id = _id(seed);
        if (id == 0) return;
        ViCoc.Deal memory d = vc.getDeal(id);
        vm.prank(bySeller ? d.seller : d.buyer);
        try vc.resolveExpiredDispute(id) {} catch {}
    }

    function claim(uint256 seed, bool bySeller) external {
        uint256 id = _id(seed);
        if (id == 0) return;
        ViCoc.Deal memory d = vc.getDeal(id);
        vm.prank(bySeller ? d.seller : d.buyer);
        try vc.claim(id) {} catch {}
    }

    function warp(uint256 dt) external {
        skip(bound(dt, 0, 40 days));
    }

    function setBlocked(uint256 idx, bool b) external {
        usdc.setBlocked(actors[idx % 3], b);
    }

    function setReturnFalse(bool b) external {
        usdc.setReturnFalseOnBlock(b);
    }
}

contract ViCocInvariantTest is Test {
    ViCoc internal vc;
    MockERC20 internal usdc;
    ViCocHandler internal handler;

    function setUp() public {
        usdc = new MockERC20("Mock USDC", "mUSDC", 6);
        address arbiter = makeAddr("arbiter");
        vc = new ViCoc(address(usdc), arbiter);
        address[3] memory actors = [makeAddr("a0"), makeAddr("a1"), makeAddr("a2")];
        handler = new ViCocHandler(vc, usdc, arbiter, actors);
        targetContract(address(handler));
    }

    /// PROPERTY: USDC held == escrowed amounts of live deals + all unclaimed credits.
    function invariant_BalanceEqualsOutstandingLiabilities() public view {
        uint256 total;
        uint256 n = vc.nextDealId();
        for (uint256 id = 1; id < n; ++id) {
            ViCoc.Deal memory d = vc.getDeal(id);
            if (
                d.status == ViCoc.Status.Funded || d.status == ViCoc.Status.Shipped
                    || d.status == ViCoc.Status.Disputed
            ) {
                total += d.amount;
            }
            total += vc.claimable(id, d.buyer) + vc.claimable(id, d.seller);
        }
        assertEq(usdc.balanceOf(address(vc)), total);
    }

    /// PROPERTY: claimable is only ever credited for terminal deals and never exceeds the deposit.
    function invariant_ClaimableBoundedAndOnlyTerminal() public view {
        uint256 n = vc.nextDealId();
        for (uint256 id = 1; id < n; ++id) {
            ViCoc.Deal memory d = vc.getDeal(id);
            uint256 c = vc.claimable(id, d.buyer) + vc.claimable(id, d.seller);
            assertLe(c, d.amount);
            if (
                d.status == ViCoc.Status.Funded || d.status == ViCoc.Status.Shipped
                    || d.status == ViCoc.Status.Disputed
            ) {
                assertEq(c, 0);
            }
        }
    }
}
