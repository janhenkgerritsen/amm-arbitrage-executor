// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

import {BlackholeV3Executor} from "../src/libraries/BlackholeV3Executor.sol";
import {IAlgebraSwapCallback} from "../src/interfaces/IAlgebraSwapCallback.sol";
import {MockBlackholeV3Pool} from "./mocks/MockBlackholeV3Pool.sol";
import {MockERC20} from "./mocks/MockERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract TestBlackholeV3Executor is IAlgebraSwapCallback {
    function execute(uint256 amountIn, address recipient, bytes memory data) external returns (uint256 amountOut) {
        return BlackholeV3Executor.execute(amountIn, recipient, data);
    }

    function algebraSwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata data) external override {
        BlackholeV3Executor.CallbackData memory info = abi.decode(data, (BlackholeV3Executor.CallbackData));

        uint256 amountToPay = amount0Delta > 0 ? uint256(amount0Delta) : uint256(amount1Delta);

        IERC20(info.tokenIn).transfer(msg.sender, amountToPay);
    }
}

contract BlackholeV3ExecutorTest is Test {
    MockERC20 token0;
    MockERC20 token1;
    MockBlackholeV3Pool pool;
    TestBlackholeV3Executor executor;

    function setUp() public {
        token0 = new MockERC20("Token0", "TK0", 18);
        token1 = new MockERC20("Token1", "TK1", 18);
        pool = new MockBlackholeV3Pool(address(token0), address(token1));
        executor = new TestBlackholeV3Executor();

        token0.mint(address(pool), 1_000 ether);
        token1.mint(address(pool), 1_000 ether);
        token0.mint(address(executor), 100 ether);
        token1.mint(address(executor), 100 ether);
    }

    function testSwapSuccessToken0In() public {
        uint256 amountIn = 10 ether;
        uint256 amountOut = 9 ether;

        pool.setNextAmountOut(amountOut);

        // pool, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pool), address(token0), address(token1));

        uint256 returned = executor.execute(amountIn, address(executor), data);

        assertEq(returned, amountOut, "execute should return amountOut");
        assertEq(token0.balanceOf(address(executor)), 100 ether - amountIn, "executor token0 balance");
        assertEq(token1.balanceOf(address(executor)), 100 ether + amountOut, "executor token1 balance");
        assertEq(token0.balanceOf(address(pool)), 1_000 ether + amountIn, "pool token0 balance");
        assertEq(token1.balanceOf(address(pool)), 1_000 ether - amountOut, "pool token1 balance");
    }

    function testSwapSuccessToken1In() public {
        uint256 amountIn = 10 ether;
        uint256 amountOut = 9 ether;

        pool.setNextAmountOut(amountOut);

        // pool, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pool), address(token1), address(token0));

        uint256 returned = executor.execute(amountIn, address(executor), data);

        assertEq(returned, amountOut, "execute should return amountOut");
        assertEq(token0.balanceOf(address(executor)), 100 ether + amountOut, "executor token0 balance");
        assertEq(token1.balanceOf(address(executor)), 100 ether - amountIn, "executor token1 balance");
        assertEq(token0.balanceOf(address(pool)), 1_000 ether - amountOut, "pool token0 balance");
        assertEq(token1.balanceOf(address(pool)), 1_000 ether + amountIn, "pool token1 balance");
    }

    function testSwapWithOtherRecipient() public {
        uint256 amountIn = 10 ether;
        uint256 expectedAmountOut = 9 ether;

        pool.setNextAmountOut(expectedAmountOut);

        // pool, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pool), address(token0), address(token1));
        address recipient = address(0x123);

        uint256 returned = executor.execute(amountIn, recipient, data);

        assertEq(returned, expectedAmountOut, "execute should return expectedAmountOut");
        assertEq(token0.balanceOf(recipient), 0, "recipient token0 balance");
        assertEq(token1.balanceOf(recipient), expectedAmountOut, "recipient token1 balance");
        assertEq(token0.balanceOf(address(executor)), 100 ether - amountIn, "executor token0 balance");
        assertEq(token1.balanceOf(address(executor)), 100 ether, "executor token1 balance");
        assertEq(token0.balanceOf(address(pool)), 1_000 ether + amountIn, "pool token0 balance");
        assertEq(token1.balanceOf(address(pool)), 1_000 ether - expectedAmountOut, "pool token1 balance");
    }

    function testRevertForInvalidTokens() public {
        IERC20 invalidToken = new MockERC20("Invalid", "INV", 18);

        // pool, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pool), address(invalidToken), address(token1));

        vm.expectRevert(BlackholeV3Executor.InvalidTokens.selector);
        executor.execute(10 ether, address(executor), data);
    }

    function testRevertForInsufficientInputAmount() public {
        // pool, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pool), address(token0), address(token1));

        vm.expectRevert(BlackholeV3Executor.InsufficientInputAmount.selector);
        executor.execute(0, address(executor), data);
    }
}
