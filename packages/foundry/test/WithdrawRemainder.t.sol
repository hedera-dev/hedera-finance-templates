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

    function test_IssuerRecoversEverythingAfterStop() public {
        CouponBond bond = _bond();
        token.mint(address(bond), 15300 * SCALE);
        vm.deal(address(bond), 5 ether);
        vm.startPrank(issuer);
        bond.start();
        bond.stop();
        bond.withdrawRemainder(payable(issuer));
        vm.stopPrank();
        assertEq(token.balanceOf(issuer), 15300 * SCALE);
        assertEq(issuer.balance, 5 ether);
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

    function test_MoneyOwedToAHolderStaysClaimable() public {
        CouponBond bond = _bond();
        token.mint(address(bond), 15300 * SCALE);
        token.setRefusing(investorA, true);
        vm.prank(issuer);
        bond.start();
        vm.warp(bond.dueTime());
        bond.payCoupon();
        uint256 owed = bond.unpaidOf(investorA);
        assertEq(owed, 100 * SCALE);
        vm.startPrank(issuer);
        bond.stop();
        bond.withdrawRemainder(payable(issuer));
        vm.stopPrank();
        assertEq(token.balanceOf(address(bond)), owed, "money owed to the holder stays");
        token.setRefusing(investorA, false);
        bond.claimFor(investorA);
        assertEq(token.balanceOf(investorA), owed);
    }
}
