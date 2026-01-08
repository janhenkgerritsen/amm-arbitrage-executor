// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import {Executor} from "../src/Executor.sol";
import {ExecutorOwnable} from "../src/ExecutorOwnable.sol";
import {MockERC20} from "./mocks/MockERC20.sol";

contract ExecutorTest is Test {
    Executor internal executor;
    MockERC20 internal token;

    function setUp() public {
        token = new MockERC20("Token", "TKN", 18);
        executor = new Executor();
    }

    function testWithdrawTokenByOwner() public {
        uint256 amountIn = 5 ether;
        token.mint(address(executor), amountIn);

        address recipient = address(0xBEEF);

        uint256 execBalanceBefore = token.balanceOf(address(executor));
        uint256 recipientBefore = token.balanceOf(recipient);

        // owner == this test contract, because it deployed the executor
        executor.withdrawToken(address(token), recipient, 2 ether);

        uint256 execBalanceAfter = token.balanceOf(address(executor));
        uint256 recipientAfter = token.balanceOf(recipient);

        assertEq(execBalanceAfter, execBalanceBefore - 2 ether, "executor balance mismatch after withdraw");
        assertEq(recipientAfter, recipientBefore + 2 ether, "recipient balance mismatch after withdraw");
    }

    function testSweepTokenByOwner() public {
        uint256 amount = 7 ether;
        token.mint(address(executor), amount);

        address recipient = address(0xCAFE);

        uint256 execBalanceBefore = token.balanceOf(address(executor));
        uint256 recipientBefore = token.balanceOf(recipient);
        assertEq(execBalanceBefore, amount, "precondition: executor balance");

        executor.sweepToken(address(token), recipient);

        uint256 execBalanceAfter = token.balanceOf(address(executor));
        uint256 recipientAfter = token.balanceOf(recipient);

        assertEq(execBalanceAfter, 0, "executor should be fully swept");
        assertEq(recipientAfter, recipientBefore + amount, "recipient must receive full balance");
    }

    function testWithdrawTokenRevertsForNonOwner() public {
        uint256 amount = 3 ether;
        token.mint(address(executor), amount);

        address attacker = address(0xDEAD);

        vm.prank(attacker);
        vm.expectRevert(ExecutorOwnable.NotOwner.selector);
        executor.withdrawToken(address(token), attacker, 1 ether);
    }

    function testSweepTokenRevertsForNonOwner() public {
        uint256 amount = 3 ether;
        token.mint(address(executor), amount);

        address attacker = address(0xDEAD);

        vm.prank(attacker);
        vm.expectRevert(ExecutorOwnable.NotOwner.selector);
        executor.sweepToken(address(token), attacker);
    }

    function testTransferOwnershipAndWithdraw() public {
        uint256 amount = 4 ether;
        token.mint(address(executor), amount);

        address newOwner = address(0x1234);

        // current owner (this test contract) transfers ownership
        executor.transferOwnership(newOwner);
        assertEq(executor.owner(), newOwner, "owner should be newOwner");

        // old owner should no longer be able to withdraw
        vm.expectRevert(ExecutorOwnable.NotOwner.selector);
        executor.withdrawToken(address(token), address(this), 1 ether);

        // new owner can withdraw
        vm.prank(newOwner);
        executor.withdrawToken(address(token), newOwner, 2 ether);

        assertEq(token.balanceOf(newOwner), 2 ether, "newOwner should receive withdrawn amount");
    }
}
