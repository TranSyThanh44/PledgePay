// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ViCocTestBase} from "./ViCoc.Base.t.sol";
import {ViCoc} from "../ViCoc.sol";

contract ViCocRevertTest is ViCocTestBase {
    function _wrongStatus(ViCoc.Status s) internal pure returns (bytes memory) {
        return abi.encodeWithSelector(ViCoc.WrongStatus.selector, s);
    }

    // ---------------------------------------------------------------- createDeal inputs

    function test_CreateDeal_RevertsZeroSeller() public {
        vm.prank(buyer);
        vm.expectRevert(ViCoc.ZeroAddress.selector);
        vc.createDeal(address(0), AMOUNT, SHIP_W, CONF_W, "");
    }

    function test_CreateDeal_RevertsSelfSeller() public {
        vm.prank(buyer);
        vm.expectRevert(ViCoc.InvalidSeller.selector);
        vc.createDeal(buyer, AMOUNT, SHIP_W, CONF_W, "");
    }

    function test_CreateDeal_RevertsAmountBelowMin() public {
        uint256 minAmt = vc.MIN_AMOUNT();
        vm.prank(buyer);
        vm.expectRevert(ViCoc.InvalidAmount.selector);
        vc.createDeal(seller, minAmt - 1, SHIP_W, CONF_W, "");
        vm.prank(buyer);
        vm.expectRevert(ViCoc.InvalidAmount.selector);
        vc.createDeal(seller, 0, SHIP_W, CONF_W, "");
    }

    function test_CreateDeal_AcceptsMinAmount() public {
        uint256 id = _createAmt(vc.MIN_AMOUNT());
        assertEq(vc.getDeal(id).amount, vc.MIN_AMOUNT());
    }

    function test_CreateDeal_RevertsAmountAboveUint128() public {
        vm.prank(buyer);
        vm.expectRevert(ViCoc.InvalidAmount.selector);
        vc.createDeal(seller, uint256(type(uint128).max) + 1, SHIP_W, CONF_W, "");
    }

    function test_CreateDeal_RevertsShipWindowOutOfRange() public {
        vm.startPrank(buyer);
        vm.expectRevert(ViCoc.InvalidWindow.selector);
        vc.createDeal(seller, AMOUNT, 1 hours - 1, CONF_W, "");
        vm.expectRevert(ViCoc.InvalidWindow.selector);
        vc.createDeal(seller, AMOUNT, 30 days + 1, CONF_W, "");
        vm.stopPrank();
    }

    function test_CreateDeal_RevertsConfirmWindowOutOfRange() public {
        vm.startPrank(buyer);
        vm.expectRevert(ViCoc.InvalidWindow.selector);
        vc.createDeal(seller, AMOUNT, SHIP_W, 1 hours - 1, "");
        vm.expectRevert(ViCoc.InvalidWindow.selector);
        vc.createDeal(seller, AMOUNT, SHIP_W, 30 days + 1, "");
        vm.stopPrank();
    }

    function test_CreateDeal_AcceptsWindowBoundaries() public {
        vm.startPrank(buyer);
        vc.createDeal(seller, AMOUNT, 1 hours, 1 hours, "");
        vc.createDeal(seller, AMOUNT, 30 days, 30 days, "");
        vm.stopPrank();
        assertEq(vc.nextDealId(), 3);
    }

    function test_CreateDeal_NoteBoundary140Bytes() public {
        bytes memory ok = new bytes(140);
        for (uint256 i; i < 140; ++i) ok[i] = "a";
        vm.prank(buyer);
        vc.createDeal(seller, AMOUNT, SHIP_W, CONF_W, string(ok));

        bytes memory bad = new bytes(141);
        for (uint256 i; i < 141; ++i) bad[i] = "a";
        vm.prank(buyer);
        vm.expectRevert(ViCoc.NoteTooLong.selector);
        vc.createDeal(seller, AMOUNT, SHIP_W, CONF_W, string(bad));
    }

    function test_CreateDeal_NoteLimitIsBytesNotCharacters() public {
        // 71 x "é" (2 bytes each) = 142 bytes but only 71 characters
        bytes memory b = new bytes(142);
        for (uint256 i; i < 71; ++i) {
            b[2 * i] = 0xC3;
            b[2 * i + 1] = 0xA9;
        }
        vm.prank(buyer);
        vm.expectRevert(ViCoc.NoteTooLong.selector);
        vc.createDeal(seller, AMOUNT, SHIP_W, CONF_W, string(b));
    }

    function test_CreateDeal_RevertsWithoutAllowanceOrBalance() public {
        vm.prank(other);
        vm.expectRevert();
        vc.createDeal(seller, AMOUNT, SHIP_W, CONF_W, "");

        vm.prank(buyer);
        vm.expectRevert();
        vc.createDeal(seller, BUYER_FUNDS + 1, SHIP_W, CONF_W, "");
    }

    // ---------------------------------------------------------------- access control

    function test_MarkShipped_OnlySeller() public {
        uint256 id = _create();
        vm.prank(buyer);
        vm.expectRevert(ViCoc.NotSeller.selector);
        vc.markShipped(id);
        vm.prank(other);
        vm.expectRevert(ViCoc.NotSeller.selector);
        vc.markShipped(id);
    }

    function test_ConfirmReceived_OnlyBuyer() public {
        uint256 id = _shipped();
        vm.prank(seller);
        vm.expectRevert(ViCoc.NotBuyer.selector);
        vc.confirmReceived(id);
        vm.prank(other);
        vm.expectRevert(ViCoc.NotBuyer.selector);
        vc.confirmReceived(id);
    }

    function test_ClaimAfterWindow_OnlySeller() public {
        uint256 id = _shipped();
        skip(CONF_W);
        vm.prank(buyer);
        vm.expectRevert(ViCoc.NotSeller.selector);
        vc.claimAfterWindow(id);
    }

    function test_RefundExpired_OnlyBuyer() public {
        uint256 id = _create();
        skip(SHIP_W);
        vm.prank(seller);
        vm.expectRevert(ViCoc.NotBuyer.selector);
        vc.refundExpired(id);
    }

    function test_SellerRefund_OnlySeller() public {
        uint256 id = _create();
        vm.prank(buyer);
        vm.expectRevert(ViCoc.NotSeller.selector);
        vc.sellerRefund(id);
        vm.prank(other);
        vm.expectRevert(ViCoc.NotSeller.selector);
        vc.sellerRefund(id);
    }

    function test_OpenDispute_OnlyBuyer() public {
        uint256 id = _shipped();
        vm.prank(seller);
        vm.expectRevert(ViCoc.NotBuyer.selector);
        vc.openDispute(id);
    }

    function test_ResolveDispute_OnlyArbiter() public {
        uint256 id = _disputed();
        address[3] memory callers = [buyer, seller, other];
        for (uint256 i; i < 3; ++i) {
            vm.prank(callers[i]);
            vm.expectRevert(ViCoc.NotArbiter.selector);
            vc.resolveDispute(id, 0);
        }
    }

    function test_ResolveExpired_OnlyParticipants() public {
        uint256 id = _disputed();
        skip(30 days);
        vm.prank(other);
        vm.expectRevert(ViCoc.NotParticipant.selector);
        vc.resolveExpiredDispute(id);
        vm.prank(arbiter);
        vm.expectRevert(ViCoc.NotParticipant.selector);
        vc.resolveExpiredDispute(id);
    }

    function test_Claim_OnlyParticipants() public {
        uint256 id = _disputed();
        vm.prank(arbiter);
        vc.resolveDispute(id, 10e6);
        vm.prank(other);
        vm.expectRevert(ViCoc.NotParticipant.selector);
        vc.claim(id);
        vm.prank(arbiter);
        vm.expectRevert(ViCoc.NotParticipant.selector);
        vc.claim(id);
    }

    // ---------------------------------------------------------------- wrong status / not found

    function test_UnknownDealIdReverts() public {
        vm.startPrank(buyer);
        vm.expectRevert(ViCoc.DealNotFound.selector);
        vc.markShipped(1);
        vm.expectRevert(ViCoc.DealNotFound.selector);
        vc.confirmReceived(99);
        vm.expectRevert(ViCoc.DealNotFound.selector);
        vc.claim(0);
        vm.expectRevert(ViCoc.DealNotFound.selector);
        vc.openDispute(1);
        vm.stopPrank();
        vm.prank(arbiter);
        vm.expectRevert(ViCoc.DealNotFound.selector);
        vc.resolveDispute(1, 0);
    }

    function test_MarkShipped_RevertsIfAlreadyShipped() public {
        uint256 id = _shipped();
        vm.prank(seller);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Shipped));
        vc.markShipped(id);
    }

    function test_ConfirmReceived_RevertsAfterCompletion() public {
        uint256 id = _create();
        vm.startPrank(buyer);
        vc.confirmReceived(id);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Completed));
        vc.confirmReceived(id);
        vm.stopPrank();
    }

    function test_ConfirmReceived_RevertsWhenDisputed() public {
        uint256 id = _disputed();
        vm.prank(buyer);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Disputed));
        vc.confirmReceived(id);
    }

    function test_ClaimAfterWindow_RevertsFromFunded() public {
        uint256 id = _create();
        skip(100 days);
        vm.prank(seller);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Funded));
        vc.claimAfterWindow(id);
    }

    function test_RefundExpired_RevertsFromShipped() public {
        uint256 id = _shipped();
        skip(100 days);
        vm.prank(buyer);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Shipped));
        vc.refundExpired(id);
    }

    function test_SellerRefund_RevertsFromTerminalStates() public {
        uint256 id = _create();
        vm.prank(buyer);
        vc.confirmReceived(id);
        vm.prank(seller);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Completed));
        vc.sellerRefund(id);

        uint256 id2 = _create();
        vm.prank(seller);
        vc.sellerRefund(id2);
        vm.prank(seller);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Refunded));
        vc.sellerRefund(id2);
    }

    function test_ResolveDispute_RevertsWhenNotDisputedOrAlreadyResolved() public {
        uint256 id = _shipped();
        vm.prank(arbiter);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Shipped));
        vc.resolveDispute(id, 0);

        uint256 id2 = _disputed();
        vm.startPrank(arbiter);
        vc.resolveDispute(id2, 0);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Resolved));
        vc.resolveDispute(id2, 0);
        vm.stopPrank();
    }

    function test_ResolveExpired_RevertsWhenNotDisputedOrAlreadyResolved() public {
        uint256 id = _shipped();
        vm.prank(buyer);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Shipped));
        vc.resolveExpiredDispute(id);

        uint256 id2 = _disputed();
        skip(30 days);
        vm.startPrank(buyer);
        vc.resolveExpiredDispute(id2);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Resolved));
        vc.resolveExpiredDispute(id2);
        vm.stopPrank();
    }

    function test_Claim_RevertsInNonTerminalStatus() public {
        uint256 id = _create();
        vm.prank(buyer);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Funded));
        vc.claim(id);
        _ship(id);
        vm.prank(seller);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Shipped));
        vc.claim(id);
        vm.prank(buyer);
        vc.openDispute(id);
        vm.prank(seller);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Disputed));
        vc.claim(id);
    }

    function test_Claim_NothingToClaimAfterNormalSettlement() public {
        uint256 id = _create();
        vm.prank(buyer);
        vc.confirmReceived(id);
        vm.prank(seller);
        vm.expectRevert(ViCoc.NothingToClaim.selector);
        vc.claim(id);
    }

    function test_OpenDispute_RevertsAfterAlreadyDisputed() public {
        uint256 id = _disputed();
        vm.prank(buyer);
        vm.expectRevert(_wrongStatus(ViCoc.Status.Disputed));
        vc.openDispute(id);
    }
}
