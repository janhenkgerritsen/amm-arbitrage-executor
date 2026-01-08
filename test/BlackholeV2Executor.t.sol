// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

import {BlackholeV2Executor} from "../src/libraries/BlackholeV2Executor.sol";
import {MockBlackholeV2Pair} from "./mocks/MockBlackholeV2Pair.sol";
import {MockERC20} from "./mocks/MockERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract TestBlackholeV2Executor {
    function execute(uint256 amountIn, address recipient, bytes memory data) external returns (uint256 amountOut) {
        return BlackholeV2Executor.execute(amountIn, recipient, data);
    }
}

contract BlackholeV2ExecutorTest is Test {
    MockERC20 token0;
    MockERC20 token1;
    MockBlackholeV2Pair pair;
    TestBlackholeV2Executor executor;

    function setUp() public {
        token0 = new MockERC20("Token0", "TK0", 18);
        token1 = new MockERC20("Token1", "TK1", 18);
        pair = new MockBlackholeV2Pair(address(token0), address(token1));
        executor = new TestBlackholeV2Executor();

        token0.mint(address(pair), 1_000 ether);
        token1.mint(address(pair), 1_000 ether);
        pair.setReserves(1_000 ether, 1_000 ether);

        token0.mint(address(executor), 100 ether);
        token1.mint(address(executor), 100 ether);
    }

    function testSwapSuccessToken0In() public {
        uint256 amountIn = 10 ether;
        uint256 expectedAmountOut = 9 ether;

        pair.setNextAmountOut(expectedAmountOut);

        // pair, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pair), address(token0), address(token1));

        uint256 returned = executor.execute(amountIn, address(executor), data);

        assertEq(returned, expectedAmountOut, "execute should return amountOut");
        assertEq(token0.balanceOf(address(executor)), 100 ether - amountIn, "executor token0 balance");
        assertEq(token1.balanceOf(address(executor)), 100 ether + expectedAmountOut, "executor token1 balance");
        assertEq(token0.balanceOf(address(pair)), 1_000 ether + amountIn, "pair token0 balance");
        assertEq(token1.balanceOf(address(pair)), 1_000 ether - expectedAmountOut, "pair token1 balance");
    }

    function testSwapSuccessToken1In() public {
        uint256 amountIn = 10 ether;
        uint256 expectedAmountOut = 9 ether;

        pair.setNextAmountOut(expectedAmountOut);

        // pair, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pair), address(token1), address(token0));

        uint256 returned = executor.execute(amountIn, address(executor), data);

        assertEq(returned, expectedAmountOut, "execute should return amountOut");
        assertEq(token0.balanceOf(address(executor)), 100 ether + expectedAmountOut, "executor token0 balance");
        assertEq(token1.balanceOf(address(executor)), 100 ether - amountIn, "executor token1 balance");
        assertEq(token0.balanceOf(address(pair)), 1_000 ether - expectedAmountOut, "pair token0 balance");
        assertEq(token1.balanceOf(address(pair)), 1_000 ether + amountIn, "pair token1 balance");
    }

    function testSwapWithOtherRecipient() public {
        uint256 amountIn = 10 ether;
        uint256 expectedAmountOut = 9 ether;

        pair.setNextAmountOut(expectedAmountOut);

        // pair, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pair), address(token0), address(token1));
        address recipient = address(0x123);

        uint256 returned = executor.execute(amountIn, recipient, data);

        assertEq(returned, expectedAmountOut, "execute should return expectedAmountOut");
        assertEq(token0.balanceOf(recipient), 0, "recipient token0 balance");
        assertEq(token1.balanceOf(recipient), expectedAmountOut, "recipient token1 balance");
        assertEq(token0.balanceOf(address(executor)), 100 ether - amountIn, "executor token0 balance");
        assertEq(token1.balanceOf(address(executor)), 100 ether, "executor token1 balance");
        assertEq(token0.balanceOf(address(pair)), 1_000 ether + amountIn, "pool token0 balance");
        assertEq(token1.balanceOf(address(pair)), 1_000 ether - expectedAmountOut, "pool token1 balance");
    }

    function testRevertForInvalidTokens() public {
        IERC20 invalidToken = new MockERC20("Invalid", "INV", 18);

        bytes memory data = abi.encode(address(pair), address(invalidToken), address(token1));

        vm.expectRevert(BlackholeV2Executor.InvalidTokens.selector);
        executor.execute(10 ether, address(executor), data);
    }

    function testRevertForInsufficientInputAmount() public {
        bytes memory data = abi.encode(address(pair), address(token0), address(token1));

        vm.expectRevert(BlackholeV2Executor.InsufficientInputAmount.selector);
        executor.execute(0, address(executor), data);
    }

    function testRevertForInsufficientOutputAmount() public {
        uint256 amountIn = 10 ether;

        pair.setNextAmountOut(0);

        bytes memory data = abi.encode(address(pair), address(token0), address(token1));

        vm.expectRevert(BlackholeV2Executor.InsufficientOutputAmount.selector);
        executor.execute(amountIn, address(executor), data);
    }
}
