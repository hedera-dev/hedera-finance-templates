// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import { Test } from "forge-std/Test.sol";
import { CouponBond } from "../contracts/CouponBond.sol";
import { MockHederaScheduleService } from "./mocks/MockHederaScheduleService.sol";
import { MockStablecoin } from "./mocks/MockStablecoin.sol";

contract WithdrawRemainderTest is Test {
    address internal constant HSS_ADDR = address(uint160(0x16b));
    address internal issuer = makeAddr("issuer");
    address internal investorA = makeAddr("investorA");
    address internal investorB = makeAddr("investorB");
    MockStablecoin internal token;
    uint256 internal constant SCALE = 1e6;

    function setUp() public {
        MockHederaScheduleService impl = new MockHederaScheduleService();
        vm.etch(HSS_ADDR, address(impl).code);
        MockHederaScheduleService hss = MockHederaScheduleService(HSS_ADDR);
        hss.setHasCapacity(true);
        hss.setScheduleResponseCode(22);
        hss.setDeleteResponseCode(22);
        token = new MockStablecoin(6);
    }

    function _bond() internal returns (CouponBond bond) {
        vm.prank(issuer);
        bond = new CouponBond(issuer, "Acme", address(token), 1000, 100, 60, 2);
        vm.startPrank(issuer);
        bond.allocate(investorA, 10);
        bond.allocate(investorB, 5);
        vm.stopPrank();
    }

    function test_StopLeavesPrincipalToHoldersAndTheRestToIssuer() public {
        CouponBond bond = _bond();
        token.mint(address(bond), 15300 * SCALE);
        vm.deal(address(bond), 5 ether);
        vm.startPrank(issuer);
        bond.start();
        bond.stop();
        assertEq(bond.unpaidOf(investorA), 10000 * SCALE);
        assertEq(bond.unpaidOf(investorB), 5000 * SCALE);
        assertEq(bond.stablecoinNeeded(), 15000 * SCALE, "the principal reads as owed after a stop");
        bond.withdrawRemainder(payable(issuer));
        vm.stopPrank();
        assertEq(token.balanceOf(issuer), 300 * SCALE, "the issuer gets the unpaid coupons, not the principal");
        assertEq(issuer.balance, 5 ether);
        assertEq(token.balanceOf(address(bond)), 15000 * SCALE);

        bond.claimFor(investorA);
        bond.claimFor(investorB);
        assertEq(token.balanceOf(investorA), 10000 * SCALE);
        assertEq(token.balanceOf(investorB), 5000 * SCALE);
        assertEq(token.balanceOf(address(bond)), 0, "nothing is left behind");
        assertEq(bond.totalUnpaid(), 0);
    }

    function test_HoldersCanClaimBeforeTheIssuerWithdraws() public {
        CouponBond bond = _bond();
        token.mint(address(bond), 15300 * SCALE);
        vm.startPrank(issuer);
        bond.start();
        bond.stop();
        vm.stopPrank();
        bond.claimFor(investorA);
        bond.claimFor(investorB);
        vm.prank(issuer);
        bond.withdrawRemainder(payable(issuer));
        assertEq(token.balanceOf(investorA), 10000 * SCALE);
        assertEq(token.balanceOf(investorB), 5000 * SCALE);
        assertEq(token.balanceOf(issuer), 300 * SCALE);
        assertEq(token.balanceOf(address(bond)), 0);
    }

    function test_StopAfterACouponStillOwesTheFullPrincipal() public {
        CouponBond bond = _bond();
        token.mint(address(bond), 15300 * SCALE);
        vm.prank(issuer);
        bond.start();
        vm.warp(bond.dueTime());
        bond.payCoupon();
        vm.startPrank(issuer);
        bond.stop();
        bond.withdrawRemainder(payable(issuer));
        vm.stopPrank();
        assertEq(token.balanceOf(issuer), 150 * SCALE, "only the coupon that will never be paid");
        bond.claimFor(investorA);
        bond.claimFor(investorB);
        assertEq(token.balanceOf(investorA), 10100 * SCALE);
        assertEq(token.balanceOf(investorB), 5050 * SCALE);
        assertEq(token.balanceOf(address(bond)), 0);
    }

    function test_UnderfundedStopGivesTheIssuerNoStablecoin() public {
        CouponBond bond = _bond();
        token.mint(address(bond), 9000 * SCALE);
        vm.startPrank(issuer);
        bond.start();
        bond.stop();
        bond.withdrawRemainder(payable(issuer));
        vm.stopPrank();
        assertEq(token.balanceOf(issuer), 0);
        assertEq(token.balanceOf(address(bond)), 9000 * SCALE);

        bond.claimFor(investorB);
        assertEq(token.balanceOf(investorB), 5000 * SCALE);
        vm.expectRevert();
        bond.claimFor(investorA);

        // The debt is still on the books: once the bond is topped up the holder is paid in full.
        assertEq(bond.unpaidOf(investorA), 10000 * SCALE);
        token.mint(address(bond), 6000 * SCALE);
        bond.claimFor(investorA);
        assertEq(token.balanceOf(investorA), 10000 * SCALE);
        assertEq(token.balanceOf(address(bond)), 0);
    }

    function test_SurplusAfterMaturity() public {
        CouponBond bond = _bond();
        token.mint(address(bond), 15400 * SCALE);
        vm.prank(issuer);
        bond.start();
        vm.warp(bond.dueTime());
        bond.payCoupon();
        vm.warp(bond.dueTime());
        bond.payCoupon();
        vm.prank(issuer);
        bond.withdrawRemainder(payable(issuer));
        assertEq(token.balanceOf(issuer), 100 * SCALE);
    }

    function test_NotWhileRunning() public {
        CouponBond bond = _bond();
        token.mint(address(bond), 15300 * SCALE);
        vm.startPrank(issuer);
        bond.start();
        vm.expectRevert(CouponBond.StillRunning.selector);
        bond.withdrawRemainder(payable(issuer));
        vm.stopPrank();
    }

    function test_NotBeforeStart() public {
        CouponBond bond = _bond();
        vm.prank(issuer);
        vm.expectRevert(CouponBond.StillRunning.selector);
        bond.withdrawRemainder(payable(issuer));
    }

    function test_OnlyIssuer() public {
        CouponBond bond = _bond();
        vm.startPrank(issuer);
        bond.start();
        bond.stop();
        vm.stopPrank();
        vm.prank(investorA);
        vm.expectRevert();
        bond.withdrawRemainder(payable(investorA));
    }

    function test_MoneyOwedFromACouponIsAddedToThePrincipal() public {
        CouponBond bond = _bond();
        token.mint(address(bond), 15300 * SCALE);
        token.setRefusing(investorA, true);
        vm.prank(issuer);
        bond.start();
        vm.warp(bond.dueTime());
        bond.payCoupon();
        assertEq(bond.unpaidOf(investorA), 100 * SCALE);
        vm.startPrank(issuer);
        bond.stop();
        bond.withdrawRemainder(payable(issuer));
        vm.stopPrank();
        uint256 owedA = bond.unpaidOf(investorA);
        assertEq(owedA, 10100 * SCALE, "the missed coupon plus the principal");
        assertEq(token.balanceOf(issuer), 150 * SCALE);
        assertEq(token.balanceOf(address(bond)), owedA + 5000 * SCALE, "money owed to holders stays");
        token.setRefusing(investorA, false);
        bond.claimFor(investorA);
        bond.claimFor(investorB);
        assertEq(token.balanceOf(investorA), owedA);
        assertEq(token.balanceOf(investorB), 5050 * SCALE);
        assertEq(token.balanceOf(address(bond)), 0);
    }
}
