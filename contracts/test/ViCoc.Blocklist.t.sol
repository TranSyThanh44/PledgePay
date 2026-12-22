// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ViCocTestBase} from "./ViCoc.Base.t.sol";
import {ViCoc} from "../ViCoc.sol";
import {FeeOnTransferERC20} from "../test-helpers/MockERC20.sol";

contract ViCocBlocklistTest is ViCocTestBase {
    // ------------------------------------------------ confirmReceived w/ blocked seller

    function test_ConfirmReceived_BlockedSeller_CompletesAndDefers() public {
        uint256 id = _shipped();
        usdc.setBlocked(seller, true);

        vm.expectEmit(true, true, false, true, address(vc));
        emit DealCompleted(id, seller, AMOUNT);
        vm.expectEmit(true, true, false, true, address(vc));
        emit PayoutDeferred(id, seller, AMOUNT);
        vm.prank(buyer);
        vc.confirmReceived(id);

        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Completed));
        assertEq(vc.claimable(id, seller), AMOUNT);
        assertEq(vc.claimable(id, buyer), 0);
        assertEq(usdc.balanceOf(seller), 0);
        assertEq(usdc.balanceOf(address(vc)), AMOUNT);
    }

    function test_Claim_BlockedSellerCannotClaimUntilUnblocked() public {
        uint256 id = _create();
        usdc.setBlocked(seller, true);
        vm.prank(buyer);
        vc.confirmReceived(id);

        // still blocked: claim reverts and the credit is preserved
        vm.prank(seller);
        vm.expectRevert();
        vc.claim(id);
        assertEq(vc.claimable(id, seller), AMOUNT);
        assertEq(usdc.balanceOf(address(vc)), AMOUNT);

        usdc.setBlocked(seller, false);
        vm.expectEmit(true, true, false, true, address(vc));
        emit Claimed(id, seller, AMOUNT);
        vm.prank(seller);
        vc.claim(id);
        assertEq(usdc.balanceOf(seller), AMOUNT);
        assertEq(usdc.balanceOf(address(vc)), 0);
        assertEq(vc.claimable(id, seller), 0);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Completed));

        vm.prank(seller);
        vm.expectRevert(ViCoc.NothingToClaim.selector);
        vc.claim(id);
    }

    function test_ConfirmReceived_BlockedBuyerDoesNotAffectSellerPayout() public {
        uint256 id = _create();
        usdc.setBlocked(buyer, true);
        vm.prank(buyer);
        vc.confirmReceived(id);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Completed));
        assertEq(usdc.balanceOf(seller), AMOUNT);
        assertEq(vc.claimable(id, seller), 0);
        assertEq(vc.claimable(id, buyer), 0);
    }

    function test_ConfirmReceived_ReturnFalseTokenAlsoDefers() public {
        uint256 id = _create();
        usdc.setReturnFalseOnBlock(true);
        usdc.setBlocked(seller, true);
        vm.expectEmit(true, true, false, true, address(vc));
        emit PayoutDeferred(id, seller, AMOUNT);
        vm.prank(buyer);
        vc.confirmReceived(id);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Completed));
        assertEq(vc.claimable(id, seller), AMOUNT);

        usdc.setBlocked(seller, false);
        vm.prank(seller);
        vc.claim(id);
        assertEq(usdc.balanceOf(seller), AMOUNT);
    }

    // ------------------------------------------------ claimAfterWindow w/ blocked seller

    function test_ClaimAfterWindow_BlockedSeller_CompletesAndDefers() public {
        uint256 id = _shipped();
        skip(CONF_W);
        usdc.setBlocked(seller, true);

        vm.expectEmit(true, true, false, true, address(vc));
        emit PayoutDeferred(id, seller, AMOUNT);
        vm.prank(seller);
        vc.claimAfterWindow(id);

        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Completed));
        assertEq(vc.claimable(id, seller), AMOUNT);
        assertEq(usdc.balanceOf(address(vc)), AMOUNT);

        usdc.setBlocked(seller, false);
        vm.prank(seller);
        vc.claim(id);
        assertEq(usdc.balanceOf(seller), AMOUNT);
        assertEq(usdc.balanceOf(address(vc)), 0);
    }

    // ------------------------------------------------ refunds w/ blocked buyer

    function test_RefundExpired_BlockedBuyer_RefundsAndDefers() public {
        uint256 id = _create();
        skip(SHIP_W);
        usdc.setBlocked(buyer, true);

        vm.expectEmit(true, true, false, true, address(vc));
        emit DealRefunded(id, buyer, AMOUNT);
        vm.expectEmit(true, true, false, true, address(vc));
        emit PayoutDeferred(id, buyer, AMOUNT);
        vm.prank(buyer);
        vc.refundExpired(id);

        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Refunded));
        assertEq(vc.claimable(id, buyer), AMOUNT);
        assertEq(vc.claimable(id, seller), 0);
        assertEq(usdc.balanceOf(address(vc)), AMOUNT);

        vm.prank(buyer);
        vm.expectRevert();
        vc.claim(id);

        usdc.setBlocked(buyer, false);
        vm.expectEmit(true, true, false, true, address(vc));
        emit Claimed(id, buyer, AMOUNT);
        vm.prank(buyer);
        vc.claim(id);
        assertEq(usdc.balanceOf(buyer), BUYER_FUNDS);
        assertEq(usdc.balanceOf(address(vc)), 0);
    }

    function test_SellerRefund_BlockedBuyer_RefundsAndDefers() public {
        uint256 id = _shipped();
        usdc.setBlocked(buyer, true);
        vm.expectEmit(true, true, false, true, address(vc));
        emit PayoutDeferred(id, buyer, AMOUNT);
        vm.prank(seller);
        vc.sellerRefund(id);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Refunded));
        assertEq(vc.claimable(id, buyer), AMOUNT);

        // seller is unaffected: nothing to claim, not blocked
        vm.prank(seller);
        vm.expectRevert(ViCoc.NothingToClaim.selector);
        vc.claim(id);

        usdc.setBlocked(buyer, false);
        vm.prank(buyer);
        vc.claim(id);
        assertEq(usdc.balanceOf(buyer), BUYER_FUNDS);
    }

    function test_SellerRefund_FromDisputed_BlockedBuyerDefers() public {
        uint256 id = _disputed();
        usdc.setBlocked(buyer, true);
        vm.prank(seller);
        vc.sellerRefund(id);
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Refunded));
        assertEq(vc.claimable(id, buyer), AMOUNT);
    }

    function test_Refund_ReturnFalseTokenAlsoDefers() public {
        uint256 id = _create();
        usdc.setReturnFalseOnBlock(true);
        usdc.setBlocked(buyer, true);
        vm.expectEmit(true, true, false, true, address(vc));
        emit PayoutDeferred(id, buyer, AMOUNT);
        vm.prank(seller);
        vc.sellerRefund(id);
        assertEq(vc.claimable(id, buyer), AMOUNT);
    }

    // ------------------------------------------------ dispute claims are independent

    function test_ResolvedDispute_BlockedSellerDoesNotBlockBuyerClaim() public {
        uint256 id = _disputed();
        vm.prank(arbiter);
        vc.resolveDispute(id, 40e6);
        usdc.setBlocked(seller, true);

        vm.prank(seller);
        vm.expectRevert();
        vc.claim(id);
        assertEq(vc.claimable(id, seller), 40e6);

        // buyer unaffected
        vm.prank(buyer);
        vc.claim(id);
        assertEq(usdc.balanceOf(buyer), BUYER_FUNDS - 40e6);
        assertEq(usdc.balanceOf(address(vc)), 40e6);

        usdc.setBlocked(seller, false);
        vm.prank(seller);
        vc.claim(id);
        assertEq(usdc.balanceOf(seller), 40e6);
        assertEq(usdc.balanceOf(address(vc)), 0);
    }

    function test_ResolveDispute_SucceedsEvenIfPartyBlocked() public {
        uint256 id = _disputed();
        usdc.setBlocked(seller, true);
        usdc.setBlocked(buyer, true);
        vm.prank(arbiter);
        vc.resolveDispute(id, 50e6); // no transfer at resolution
        assertEq(uint8(_status(id)), uint8(ViCoc.Status.Resolved));
    }

    function test_CreateDeal_RevertsIfBuyerBlocked() public {
        usdc.setBlocked(buyer, true);
        vm.prank(buyer);
        vm.expectRevert();
        vc.createDeal(seller, AMOUNT, SHIP_W, CONF_W, "");
        assertEq(vc.nextDealId(), 1);
    }
}

contract ViCocFeeOnTransferTest is ViCocTestBase {
    function test_CreateDeal_RevertsTransferAmountMismatchOnFeeToken() public {
        FeeOnTransferERC20 fee = new FeeOnTransferERC20(100); // 1% fee
        ViCoc v = new ViCoc(address(fee), arbiter);
        fee.mint(buyer, 1_000e6);
        vm.prank(buyer);
        fee.approve(address(v), type(uint256).max);

        vm.prank(buyer);
        vm.expectRevert(ViCoc.TransferAmountMismatch.selector);
        v.createDeal(seller, AMOUNT, SHIP_W, CONF_W, "");

        // everything rolled back
        assertEq(v.nextDealId(), 1);
        assertEq(v.getUserDealIds(buyer).length, 0);
        assertEq(fee.balanceOf(buyer), 1_000e6);
        assertEq(fee.balanceOf(address(v)), 0);
    }

    function test_CreateDeal_ZeroFeeTokenStillWorks() public {
        FeeOnTransferERC20 fee = new FeeOnTransferERC20(0);
        ViCoc v = new ViCoc(address(fee), arbiter);
        fee.mint(buyer, 1_000e6);
        vm.prank(buyer);
        fee.approve(address(v), type(uint256).max);
        vm.prank(buyer);
        uint256 id = v.createDeal(seller, AMOUNT, SHIP_W, CONF_W, "");
        assertEq(id, 1);
        assertEq(fee.balanceOf(address(v)), AMOUNT);
    }
}
