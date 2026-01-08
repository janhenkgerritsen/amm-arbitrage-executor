// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

import {UniswapV2Executor} from "../src/libraries/UniswapV2Executor.sol";
import {MockUniswapV2Pair} from "./mocks/MockUniswapV2Pair.sol";
import {MockERC20} from "./mocks/MockERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract TestUniswapV2Executor {
    function execute(uint256 amountIn, address recipient, bytes memory data) external returns (uint256 amountOut) {
        return UniswapV2Executor.execute(amountIn, recipient, data);
    }
}

contract UniswapV2ExecutorTest is Test {
    MockERC20 token0;
    MockERC20 token1;
    MockUniswapV2Pair pair;
    TestUniswapV2Executor executor;

    function setUp() public {
        token0 = new MockERC20("Token0", "TK0", 18);
        token1 = new MockERC20("Token1", "TK1", 18);
        pair = new MockUniswapV2Pair(address(token0), address(token1));
        executor = new TestUniswapV2Executor();

        token0.mint(address(pair), 1_000 ether);
        token1.mint(address(pair), 1_000 ether);
        pair.setReserves(1_000 ether, 1_000 ether);

        token0.mint(address(executor), 100 ether);
        token1.mint(address(executor), 100 ether);
    }

    function testSwapSuccessForToken0In() public {
        uint256 amountIn = 10 ether;
        /// pair, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pair), address(token0), address(token1));

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        // Compute expected amount out with the Uniswap V2 constant formula
        uint256 reserveIn = 1_000 ether;
        uint256 reserveOut = 1_000 ether;
        uint256 amountInWithFee = amountIn * 997;
        uint256 expectedAmountOut = (amountInWithFee * reserveOut) / (reserveIn * 1000 + amountInWithFee);

        assertEq(amountOut, expectedAmountOut, "execute should return the correct amountOut");
        assertEq(token0.balanceOf(address(pair)), 1_000 ether + amountIn, "invalid reserve0 for pair");
        assertEq(token1.balanceOf(address(pair)), 1_000 ether - expectedAmountOut, "invalid reserve1 for pair");
        assertEq(token0.balanceOf(address(executor)), 100 ether - amountIn, "invalid balance0 for executor");
        assertEq(token1.balanceOf(address(executor)), 100 ether + expectedAmountOut, "invalid balance1 for executor");
    }

    function testSwapSuccessForToken1In() public {
        uint256 amountIn = 10 ether;
        /// pair, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pair), address(token1), address(token0));

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        // Compute expected amount out with the Uniswap V2 constant formula
        uint256 reserveIn = 1_000 ether;
        uint256 reserveOut = 1_000 ether;
        uint256 amountInWithFee = amountIn * 997;
        uint256 expectedAmountOut = (amountInWithFee * reserveOut) / (reserveIn * 1000 + amountInWithFee);

        assertEq(amountOut, expectedAmountOut, "execute should return the correct amountOut");
        assertEq(token0.balanceOf(address(pair)), 1_000 ether - expectedAmountOut, "invalid reserve0 for pair");
        assertEq(token1.balanceOf(address(pair)), 1_000 ether + amountIn, "invalid reserve1 for pair");
        assertEq(token0.balanceOf(address(executor)), 100 ether + expectedAmountOut, "invalid balance0 for executor");
        assertEq(token1.balanceOf(address(executor)), 100 ether - amountIn, "invalid balance1 for executor");
    }

    function testSwapWithAsymmetricReserves() public {
        token0.mint(address(pair), 9_000 ether); // This is on top of what is already minted in setUp()
        pair.setReserves(10_000 ether, 1_000 ether);

        uint256 amountIn = 10 ether;
        /// pair, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pair), address(token0), address(token1));

        executor.execute(amountIn, address(executor), data);

        // Compute expected amount out with the Uniswap V2 constant formula
        uint256 reserveIn = 10_000 ether;
        uint256 reserveOut = 1_000 ether;
        uint256 amountInWithFee = amountIn * 997;
        uint256 expectedAmountOut = (amountInWithFee * reserveOut) / (reserveIn * 1000 + amountInWithFee);

        assertEq(token0.balanceOf(address(executor)), 100 ether - amountIn, "invalid balance0 for executor");
        assertEq(token1.balanceOf(address(executor)), 100 ether + expectedAmountOut, "invalid balance1 for executor");
    }

    function testSwapWithOtherRecipient() public {
        uint256 amountIn = 10 ether;
        /// pair, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pair), address(token0), address(token1));

        address recipient = address(0x123);
        executor.execute(amountIn, recipient, data);

        // Compute expected amount out with the Uniswap V2 constant formula
        uint256 reserveIn = 1_000 ether;
        uint256 reserveOut = 1_000 ether;
        uint256 amountInWithFee = amountIn * 997;
        uint256 expectedAmountOut = (amountInWithFee * reserveOut) / (reserveIn * 1000 + amountInWithFee);

        assertEq(token0.balanceOf(address(executor)), 100 ether - amountIn, "invalid balance0 for executor");
        assertEq(token1.balanceOf(address(executor)), 100 ether, "invalid balance1 for executor");
        assertEq(token0.balanceOf(recipient), 0, "invalid balance0 for recipient");
        assertEq(token1.balanceOf(recipient), expectedAmountOut, "invalid balance1 for recipient");
    }

    function testRevertForInvalidTokens() public {
        IERC20 invalidToken = new MockERC20("Invalid", "INV", 18);

        /// pair, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pair), address(invalidToken), address(token1));

        vm.expectRevert(UniswapV2Executor.InvalidTokens.selector);
        executor.execute(10 ether, address(executor), data);
    }

    function testRevertForInsufficientInputAmount() public {
        /// pair, tokenIn, tokenOut
        bytes memory data = abi.encode(address(pair), address(token0), address(token1));

        vm.expectRevert(UniswapV2Executor.InsufficientInputAmount.selector);
        executor.execute(0, address(executor), data);
    }
}
