// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ViCocTestBase} from "./ViCoc.Base.t.sol";
import {ViCoc} from "../ViCoc.sol";

contract ViCocFuzzTest is ViCocTestBase {
    function testFuzz_CreateDeal_StoresTermsAndEscrows(uint256 amount, uint32 ship, uint32 conf) public {
        amount = bound(amount, vc.MIN_AMOUNT(), BUYER_FUNDS);
        ship = uint32(bound(ship, 1 hours, 30 days));
        conf = uint32(bound(conf, 1 hours, 30 days));
        vm.prank(buyer);
        uint256 id = vc.createDeal(seller, amount, ship, conf, "x");
        ViCoc.Deal memory d = vc.getDeal(id);
        assertEq(d.amount, amount);
        assertEq(d.shipWindow, ship);
        assertEq(d.confirmWindow, conf);
        assertEq(usdc.balanceOf(address(vc)), amount);
    }

    function testFuzz_CreateDeal_RevertsAmountBelowMin(uint256 amount) public {
        amount = bound(amount, 0, vc.MIN_AMOUNT() - 1);
        vm.prank(buyer);
        vm.expectRevert(ViCoc.InvalidAmount.selector);
        vc.createDeal(seller, amount, SHIP_W, CONF_W, "");
    }

    function testFuzz_CreateDeal_RevertsInvalidShipWindow(uint32 ship) public {
        vm.assume(ship < 1 hours || ship > 30 days);
        vm.prank(buyer);
        vm.expectRevert(ViCoc.InvalidWindow.selector);
        vc.createDeal(seller, AMOUNT, ship, CONF_W, "");
    }

    function testFuzz_CreateDeal_RevertsInvalidConfirmWindow(uint32 conf) public {
        vm.assume(conf < 1 hours || conf > 30 days);
        vm.prank(buyer);
        vm.expectRevert(ViCoc.InvalidWindow.selector);
        vc.createDeal(seller, AMOUNT, SHIP_W, conf, "");
    }

    function testFuzz_CreateDeal_NoteLength(uint256 len) public {
        len = bound(len, 0, 300);
        bytes memory n = new bytes(len);
        for (uint256 i; i < len; ++i) n[i] = "z";
        vm.prank(buyer);
        if (len > 140) vm.expectRevert(ViCoc.NoteTooLong.selector);
        vc.createDeal(seller, AMOUNT, SHIP_W, CONF_W, string(n));
    }

    function testFuzz_MarkShipped_Deadline(uint32 ship, uint256 dt) public {
        ship = uint32(bound(ship, 1 hours, 30 days));
        dt = bound(dt, 0, uint256(ship) * 2);
        vm.prank(buyer);
        uint256 id = vc.createDeal(seller, AMOUNT, ship, CONF_W, "");
        uint256 closedAt = block.timestamp + ship;
        skip(dt);
        vm.prank(seller);
        if (dt >= ship) vm.expectRevert(abi.encodeWithSelector(ViCoc.TooLate.selector, closedAt));
        vc.markShipped(id);
        if (dt < ship) assertEq(uint8(_status(id)), uint8(ViCoc.Status.Shipped));
    }

    function testFuzz_RefundExpired_Deadline(uint32 ship, uint256 dt) public {
        ship = uint32(bound(ship, 1 hours, 30 days));
        dt = bound(dt, 0, uint256(ship) * 2);
        vm.prank(buyer);
        uint256 id = vc.createDeal(seller, AMOUNT, ship, CONF_W, "");
        uint256 eligibleAt = block.timestamp + ship;
        skip(dt);
        vm.prank(buyer);
        if (dt < ship) vm.expectRevert(abi.encodeWithSelector(ViCoc.TooEarly.selector, eligibleAt));
        vc.refundExpired(id);
        if (dt >= ship) assertEq(usdc.balanceOf(buyer), BUYER_FUNDS);
    }

    function testFuzz_ClaimAfterWindow_Deadline(uint32 conf, uint256 dt) public {
        conf = uint32(bound(conf, 1 hours, 30 days));
        dt = bound(dt, 0, uint256(conf) * 2);
        vm.prank(buyer);
        uint256 id = vc.createDeal(seller, AMOUNT, SHIP_W, conf, "");
        _ship(id);
        uint256 eligibleAt = block.timestamp + conf;
        skip(dt);
        vm.prank(seller);
        if (dt < conf) vm.expectRevert(abi.encodeWithSelector(ViCoc.TooEarly.selector, eligibleAt));
        vc.claimAfterWindow(id);
        if (dt >= conf) assertEq(usdc.balanceOf(seller), AMOUNT);
    }

    function testFuzz_OpenDispute_Deadline(uint32 conf, uint256 dt) public {
        conf = uint32(bound(conf, 1 hours, 30 days));
        dt = bound(dt, 0, uint256(conf) * 2);
        vm.prank(buyer);
        uint256 id = vc.createDeal(seller, AMOUNT, SHIP_W, conf, "");
        _ship(id);
        uint256 closedAt = block.timestamp + conf;
        skip(dt);
        vm.prank(buyer);
        if (dt >= conf) vm.expectRevert(abi.encodeWithSelector(ViCoc.DisputeWindowClosed.selector, closedAt));
        vc.openDispute(id);
        if (dt < conf) assertEq(uint8(_status(id)), uint8(ViCoc.Status.Disputed));
    }

    function testFuzz_ResolveDispute_SplitConservesFunds(uint256 amount, uint256 sellerAmt) public {
        amount = bound(amount, vc.MIN_AMOUNT(), BUYER_FUNDS);
        sellerAmt = bound(sellerAmt, 0, amount);
        vm.prank(buyer);
        uint256 id = vc.createDeal(seller, amount, SHIP_W, CONF_W, "");
        _ship(id);
        vm.prank(buyer);
        vc.openDispute(id);
        vm.prank(arbiter);
        vc.resolveDispute(id, sellerAmt);

        assertEq(vc.claimable(id, seller), sellerAmt);
        assertEq(vc.claimable(id, buyer), amount - sellerAmt);

        if (sellerAmt > 0) {
            vm.prank(seller);
            vc.claim(id);
        }
        if (amount - sellerAmt > 0) {
            vm.prank(buyer);
            vc.claim(id);
        }
        assertEq(usdc.balanceOf(seller), sellerAmt);
        assertEq(usdc.balanceOf(buyer), BUYER_FUNDS - sellerAmt);
        assertEq(usdc.balanceOf(address(vc)), 0);
    }

    function testFuzz_ResolveDispute_RevertsOverAmount(uint256 amount, uint256 over) public {
        amount = bound(amount, vc.MIN_AMOUNT(), BUYER_FUNDS);
        over = bound(over, amount + 1, type(uint256).max);
        vm.prank(buyer);
        uint256 id = vc.createDeal(seller, amount, SHIP_W, CONF_W, "");
        _ship(id);
        vm.prank(buyer);
        vc.openDispute(id);
        vm.prank(arbiter);
        vm.expectRevert(ViCoc.InvalidAmount.selector);
        vc.resolveDispute(id, over);
    }

    function testFuzz_ResolveExpired_HalfSplitBuyerGetsOdd(uint256 amount) public {
        amount = bound(amount, vc.MIN_AMOUNT(), BUYER_FUNDS);
        vm.prank(buyer);
        uint256 id = vc.createDeal(seller, amount, SHIP_W, CONF_W, "");
        _ship(id);
        vm.prank(buyer);
        vc.openDispute(id);
        skip(30 days);
        vm.prank(seller);
        vc.resolveExpiredDispute(id);
        assertEq(vc.claimable(id, seller), amount / 2);
        assertEq(vc.claimable(id, buyer), amount - amount / 2);
        assertEq(vc.claimable(id, seller) + vc.claimable(id, buyer), amount);
        assertGe(vc.claimable(id, buyer), vc.claimable(id, seller));
    }

    function testFuzz_ResolveExpired_Deadline(uint256 dt) public {
        dt = bound(dt, 0, 60 days);
        uint256 id = _disputed();
        uint256 eligibleAt = block.timestamp + 30 days;
        skip(dt);
        vm.prank(buyer);
        if (dt < 30 days) vm.expectRevert(abi.encodeWithSelector(ViCoc.TooEarly.selector, eligibleAt));
        vc.resolveExpiredDispute(id);
    }

    function testFuzz_ConfirmReceived_PaysSellerExactly(uint256 amount, bool shipFirst) public {
        amount = bound(amount, vc.MIN_AMOUNT(), BUYER_FUNDS);
        vm.prank(buyer);
        uint256 id = vc.createDeal(seller, amount, SHIP_W, CONF_W, "");
        if (shipFirst) _ship(id);
        vm.prank(buyer);
        vc.confirmReceived(id);
        assertEq(usdc.balanceOf(seller), amount);
        assertEq(usdc.balanceOf(address(vc)), 0);
    }
}
