// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ViCocTestBase} from "./ViCoc.Base.t.sol";
import {ViCoc} from "../ViCoc.sol";

contract ViCocLifecycleTest is ViCocTestBase {
    // ---------------------------------------------------------------- constructor

    function test_Constructor_SetsImmutablesAndEmits() public {
        vm.expectEmit(true, true, false, false);
        emit EscrowConfigured(address(usdc), arbiter);
        ViCoc v = new ViCoc(address(usdc), arbiter);
        assertEq(address(v.usdc()), address(usdc));
        assertEq(v.arbiter(), arbiter);
        assertEq(v.nextDealId(), 1);
    }

    function test_Constructor_RevertsOnZeroUsdc() public {
        vm.expectRevert(ViCoc.ZeroAddress.selector);
        new ViCoc(address(0), arbiter);
    }

    function test_Constructor_RevertsOnZeroArbiter() public {
        vm.expectRevert(ViCoc.ZeroAddress.selector);
        new ViCoc(address(usdc), address(0));
    }

    // ---------------------------------------------------------------- createDeal

    function test_CreateDeal_StoresDealAndEscrowsFunds() public {
        uint256 id = _create();
        assertEq(id, 1);
        assertEq(vc.nextDealId(), 2);
        ViCoc.Deal memory d = vc.getDeal(id);
        assertEq(d.buyer, buyer);
        assertEq(d.seller, seller);
        assertEq(d.amount, AMOUNT);
        assertEq(d.createdAt, block.timestamp);
        assertEq(uint256(d.shippedAt), 0);
        assertEq(uint256(d.disputedAt), 0);
        assertEq(d.shipWindow, SHIP_W);
        assertEq(d.confirmWindow, CONF_W);
        assertEq(uint8(d.status), uint8(ViCoc.Status.Funded));
        assertEq(d.note, "note");
        assertEq(usdc.balanceOf(address(vc)), AMOUNT);
        assertEq(usdc.balanceOf(buyer), BUYER_FUNDS - AMOUNT);
    }

    function test_CreateDeal_IndexesBothParties() public {
        uint256 id1 = _create();
        uint256 id2 = _create();
        uint256[] memory b = vc.getUserDealIds(buyer);
        uint256[] memory s = vc.getUserDealIds(seller);
        assertEq(b.length, 2);
        assertEq(s.length, 2);
        assertEq(b[0], id1);
        assertEq(b[1], id2);
        assertEq(s[0], id1);
        assertEq(s[1], id2);
        assertEq(vc.getUserDealIds(other).length, 0);
    }

    function test_CreateDeal_EmitsDealCreated() public {
        vm.expectEmit(true, true, true, true, address(vc));
        emit DealCreated(1, buyer, seller, AMOUNT, SHIP_W, CONF_W, "hello");
        vm.prank(buyer);
        vc.createDeal(seller, AMOUNT, SHIP_W, CONF_W, "hello");
    }

    function test_GetDeal_RevertsForUnknownId() public {
        vm.expectRevert(ViCoc.DealNotFound.selector);
        vc.getDeal(1);
        vm.expectRevert(ViCoc.DealNotFound.selector);
        vc.getDeal(0);
    }

    // ---------------------------------------------------------------- happy path

    function test_HappyPath_CreateShipConfirm() public {
        uint256 id = _create();

        vm.expectEmit(true, false, false, true, address(vc));
        emit DealShipped(id, uint48(block.timestamp));
        _ship(id);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Shipped));
        assertEq(vc.getDeal(id).shippedAt, block.timestamp);

        vm.expectEmit(true, true, false, true, address(vc));
        emit DealCompleted(id, seller, AMOUNT);
        vm.prank(buyer);
        vc.confirmReceived(id);

        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Completed));
        assertEq(usdc.balanceOf(seller), AMOUNT);
        assertEq(usdc.balanceOf(address(vc)), 0);
        assertEq(vc.claimable(id, seller), 0);
    }

    function test_ConfirmReceived_WithoutShippingSettlesToSeller() public {
        uint256 id = _create();
        vm.prank(buyer);
        vc.confirmReceived(id);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Completed));
        assertEq(usdc.balanceOf(seller), AMOUNT);
        assertEq(usdc.balanceOf(address(vc)), 0);
    }

    // ---------------------------------------------------------------- claimAfterWindow

    function test_ClaimAfterWindow_RevertsBeforeWindow() public {
        uint256 id = _shipped();
        uint256 eligibleAt = block.timestamp + CONF_W;
        skip(CONF_W - 1);
        vm.prank(seller);
        vm.expectRevert(abi.encodeWithSelector(ViCoc.TooEarly.selector, eligibleAt));
        vc.claimAfterWindow(id);
    }

    function test_ClaimAfterWindow_SucceedsExactlyAtDeadline() public {
        uint256 id = _shipped();
        skip(CONF_W);
        vm.expectEmit(true, true, false, true, address(vc));
        emit DealCompleted(id, seller, AMOUNT);
        vm.prank(seller);
        vc.claimAfterWindow(id);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Completed));
        assertEq(usdc.balanceOf(seller), AMOUNT);
    }

    function test_ClaimAfterWindow_SucceedsLongAfterWindow() public {
        uint256 id = _shipped();
        skip(CONF_W + 100 days);
        vm.prank(seller);
        vc.claimAfterWindow(id);
        assertEq(usdc.balanceOf(seller), AMOUNT);
    }

    // ---------------------------------------------------------------- refundExpired

    function test_RefundExpired_RevertsBeforeShipWindow() public {
        uint256 id = _create();
        uint256 eligibleAt = block.timestamp + SHIP_W;
        skip(SHIP_W - 1);
        vm.prank(buyer);
        vm.expectRevert(abi.encodeWithSelector(ViCoc.TooEarly.selector, eligibleAt));
        vc.refundExpired(id);
    }

    function test_RefundExpired_SucceedsAtDeadline() public {
        uint256 id = _create();
        skip(SHIP_W);
        vm.expectEmit(true, true, false, true, address(vc));
        emit DealRefunded(id, buyer, AMOUNT);
        vm.prank(buyer);
        vc.refundExpired(id);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Refunded));
        assertEq(usdc.balanceOf(buyer), BUYER_FUNDS);
        assertEq(usdc.balanceOf(address(vc)), 0);
    }

    function test_RefundExpired_SucceedsAfterDeadline() public {
        uint256 id = _create();
        skip(SHIP_W + 5 days);
        vm.prank(buyer);
        vc.refundExpired(id);
        assertEq(usdc.balanceOf(buyer), BUYER_FUNDS);
    }

    // ---------------------------------------------------------------- markShipped

    function test_MarkShipped_SucceedsOneSecondBeforeDeadline() public {
        uint256 id = _create();
        skip(SHIP_W - 1);
        _ship(id);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Shipped));
    }

    function test_MarkShipped_RevertsTooLateAtDeadline() public {
        uint256 id = _create();
        uint256 closedAt = block.timestamp + SHIP_W;
        skip(SHIP_W);
        vm.prank(seller);
        vm.expectRevert(abi.encodeWithSelector(ViCoc.TooLate.selector, closedAt));
        vc.markShipped(id);
    }

    function test_MarkShipped_RevertsTooLateAfterDeadline() public {
        uint256 id = _create();
        uint256 closedAt = block.timestamp + SHIP_W;
        skip(SHIP_W + 1 days);
        vm.prank(seller);
        vm.expectRevert(abi.encodeWithSelector(ViCoc.TooLate.selector, closedAt));
        vc.markShipped(id);
    }

    // ---------------------------------------------------------------- sellerRefund

    function test_SellerRefund_FromFunded() public {
        uint256 id = _create();
        vm.expectEmit(true, true, false, true, address(vc));
        emit DealRefunded(id, buyer, AMOUNT);
        vm.prank(seller);
        vc.sellerRefund(id);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Refunded));
        assertEq(usdc.balanceOf(buyer), BUYER_FUNDS);
        assertEq(usdc.balanceOf(address(vc)), 0);
    }

    function test_SellerRefund_FromShipped() public {
        uint256 id = _shipped();
        vm.prank(seller);
        vc.sellerRefund(id);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Refunded));
        assertEq(usdc.balanceOf(buyer), BUYER_FUNDS);
    }

    function test_SellerRefund_FromDisputed() public {
        uint256 id = _disputed();
        vm.prank(seller);
        vc.sellerRefund(id);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Refunded));
        assertEq(usdc.balanceOf(buyer), BUYER_FUNDS);
        assertEq(usdc.balanceOf(address(vc)), 0);
    }

    // ---------------------------------------------------------------- openDispute

    function test_OpenDispute_WithinWindowFreezesDeal() public {
        uint256 id = _shipped();
        skip(CONF_W - 1);
        vm.expectEmit(true, false, false, true, address(vc));
        emit DisputeOpened(id, uint48(block.timestamp));
        vm.prank(buyer);
        vc.openDispute(id);
        ViCoc.Deal memory d = vc.getDeal(id);
        assertEq(uint8(d.status), uint8(ViCoc.Status.Disputed));
        assertEq(d.disputedAt, block.timestamp);
        // seller can no longer claim by timeout
        skip(10 days);
        vm.prank(seller);
        vm.expectRevert(abi.encodeWithSelector(ViCoc.WrongStatus.selector, ViCoc.Status.Disputed));
        vc.claimAfterWindow(id);
    }

    function test_OpenDispute_RevertsAtWindowClose() public {
        uint256 id = _shipped();
        uint256 closedAt = block.timestamp + CONF_W;
        skip(CONF_W);
        vm.prank(buyer);
        vm.expectRevert(abi.encodeWithSelector(ViCoc.DisputeWindowClosed.selector, closedAt));
        vc.openDispute(id);
    }

    function test_OpenDispute_RevertsFromFunded() public {
        uint256 id = _create();
        vm.prank(buyer);
        vm.expectRevert(abi.encodeWithSelector(ViCoc.WrongStatus.selector, ViCoc.Status.Funded));
        vc.openDispute(id);
    }

    // ---------------------------------------------------------------- resolveDispute + claim

    function test_ResolveDispute_SplitAndBothPartiesClaim() public {
        uint256 id = _disputed();
        uint256 sAmt = 30e6;
        vm.expectEmit(true, true, false, true, address(vc));
        emit DisputeResolved(id, arbiter, sAmt, AMOUNT - sAmt, false);
        vm.prank(arbiter);
        vc.resolveDispute(id, sAmt);

        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Resolved));
        assertEq(vc.claimable(id, seller), sAmt);
        assertEq(vc.claimable(id, buyer), AMOUNT - sAmt);
        // no transfer at resolution
        assertEq(usdc.balanceOf(address(vc)), AMOUNT);

        vm.expectEmit(true, true, false, true, address(vc));
        emit Claimed(id, seller, sAmt);
        vm.prank(seller);
        vc.claim(id);
        assertEq(usdc.balanceOf(seller), sAmt);
        assertEq(usdc.balanceOf(address(vc)), AMOUNT - sAmt);

        vm.expectEmit(true, true, false, true, address(vc));
        emit Claimed(id, buyer, AMOUNT - sAmt);
        vm.prank(buyer);
        vc.claim(id);
        assertEq(usdc.balanceOf(buyer), BUYER_FUNDS - sAmt);
        assertEq(usdc.balanceOf(address(vc)), 0);
        assertEq(vc.claimable(id, seller), 0);
        assertEq(vc.claimable(id, buyer), 0);
    }

    function test_ResolveDispute_FullToSeller() public {
        uint256 id = _disputed();
        vm.prank(arbiter);
        vc.resolveDispute(id, AMOUNT);
        vm.prank(seller);
        vc.claim(id);
        assertEq(usdc.balanceOf(seller), AMOUNT);
        vm.prank(buyer);
        vm.expectRevert(ViCoc.NothingToClaim.selector);
        vc.claim(id);
    }

    function test_ResolveDispute_FullToBuyer() public {
        uint256 id = _disputed();
        vm.prank(arbiter);
        vc.resolveDispute(id, 0);
        vm.prank(buyer);
        vc.claim(id);
        assertEq(usdc.balanceOf(buyer), BUYER_FUNDS);
        vm.prank(seller);
        vm.expectRevert(ViCoc.NothingToClaim.selector);
        vc.claim(id);
    }

    function test_ResolveDispute_ArbiterCanResolveAfterTimeout() public {
        uint256 id = _disputed();
        skip(31 days);
        vm.prank(arbiter);
        vc.resolveDispute(id, 10e6);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Resolved));
    }

    function test_ResolveDispute_RevertsWhenSellerAmountExceedsDeposit() public {
        uint256 id = _disputed();
        vm.prank(arbiter);
        vm.expectRevert(ViCoc.InvalidAmount.selector);
        vc.resolveDispute(id, AMOUNT + 1);
    }

    function test_Claim_CannotBeRepeated() public {
        uint256 id = _disputed();
        vm.prank(arbiter);
        vc.resolveDispute(id, 40e6);
        vm.startPrank(seller);
        vc.claim(id);
        vm.expectRevert(ViCoc.NothingToClaim.selector);
        vc.claim(id);
        vm.stopPrank();
    }

    // ---------------------------------------------------------------- resolveExpiredDispute

    function test_ResolveExpired_RevertsBeforeTimeout() public {
        uint256 id = _disputed();
        uint256 eligibleAt = block.timestamp + 30 days;
        skip(30 days - 1);
        vm.prank(buyer);
        vm.expectRevert(abi.encodeWithSelector(ViCoc.TooEarly.selector, eligibleAt));
        vc.resolveExpiredDispute(id);
    }

    function test_ResolveExpired_SplitsEvenlyByBuyer() public {
        uint256 id = _disputed();
        skip(30 days);
        vm.expectEmit(true, true, false, true, address(vc));
        emit DisputeResolved(id, buyer, AMOUNT / 2, AMOUNT / 2, true);
        vm.prank(buyer);
        vc.resolveExpiredDispute(id);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Resolved));
        assertEq(vc.claimable(id, seller), AMOUNT / 2);
        assertEq(vc.claimable(id, buyer), AMOUNT / 2);
    }

    function test_ResolveExpired_OddUnitGoesToBuyer_SellerCaller() public {
        uint256 odd = 100e6 + 1;
        uint256 id = _createAmt(odd);
        _ship(id);
        vm.prank(buyer);
        vc.openDispute(id);
        skip(30 days);
        vm.expectEmit(true, true, false, true, address(vc));
        emit DisputeResolved(id, seller, odd / 2, odd - odd / 2, true);
        vm.prank(seller);
        vc.resolveExpiredDispute(id);
        assertEq(vc.claimable(id, seller), 50e6);
        assertEq(vc.claimable(id, buyer), 50e6 + 1);

        vm.prank(seller);
        vc.claim(id);
        vm.prank(buyer);
        vc.claim(id);
        assertEq(usdc.balanceOf(address(vc)), 0);
        assertEq(usdc.balanceOf(seller), 50e6);
        assertEq(usdc.balanceOf(buyer), BUYER_FUNDS - 50e6);
    }
}
