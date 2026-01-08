// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

import {PharaohV2Executor} from "../../src/libraries/PharaohV2Executor.sol";
import {IPharaohV2Pair} from "../../src/interfaces/IPharaohV2Pair.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @dev Simple wrapper so we can call the internal library function.
contract TestPharaohV2ExecutorWrapper {
    function execute(uint256 amountIn, address recipient, bytes memory data) external returns (uint256 amountOut) {
        return PharaohV2Executor.execute(amountIn, recipient, data);
    }
}

contract PharaohV2ExecutorForkTest is Test {
    uint256 internal fork;

    // Avalanche C chain addresses
    address constant BLACK = 0xcd94a87696FAC69Edae3a70fE5725307Ae1c43f6;
    address constant WAVAX = 0xB31f66AA3C1e785363F0875A1B74E27b85FD66c7;
    address constant PAIR = 0xe2262Ed35F2BC65fC7c0D0E537F5ec934bF0fa00;

    TestPharaohV2ExecutorWrapper internal executor;

    function setUp() public {
        fork = vm.createSelectFork(vm.envString("AVALANCHE_RPC_URL"));
        executor = new TestPharaohV2ExecutorWrapper();
    }

    function testFork_PharaohV2Swap_BLACK_to_WAVAX() public {
        uint256 amountIn = 1e15; // 0.001 BLACK

        // Fund the executor wrapper with BLACK on the fork
        deal(BLACK, address(executor), amountIn);

        IPharaohV2Pair pair = IPharaohV2Pair(PAIR);

        // Sanity checks: token0/token1 match what we expect
        assertEq(pair.token0(), WAVAX, "pair.token0 != WAVAX");
        assertEq(pair.token1(), BLACK, "pair.token1 != BLACK");

        IERC20 black = IERC20(BLACK);
        IERC20 wavax = IERC20(WAVAX);

        uint256 pairWavaxBefore = wavax.balanceOf(PAIR);
        uint256 execBlackBefore = black.balanceOf(address(executor));
        uint256 execWavaxBefore = wavax.balanceOf(address(executor));

        // Verwachte output via on-chain pricing
        uint256 expectedAmountOut = pair.getAmountOut(amountIn, BLACK);

        // data = abi.encode(pair, tokenIn, tokenOut)
        bytes memory data = abi.encode(PAIR, BLACK, WAVAX);

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        assertEq(amountOut, expectedAmountOut, "amountOut != getAmountOut");

        uint256 pairWavaxAfter = wavax.balanceOf(PAIR);
        uint256 execBlackAfter = black.balanceOf(address(executor));
        uint256 execWavaxAfter = wavax.balanceOf(address(executor));

        // Executor spent exactly amountIn BLACK
        assertEq(execBlackAfter, execBlackBefore - amountIn, "executor BLACK balance mismatch");
        // Executor received exactly amountOut WAVAX
        assertEq(execWavaxAfter, execWavaxBefore + amountOut, "executor WAVAX balance mismatch");

        // Pair sent out exactly amountOut WAVAX. Not checking BLACK, because fees are moved out of the pair.
        assertEq(pairWavaxAfter, pairWavaxBefore - amountOut, "pair WAVAX balance mismatch");
    }

    function testFork_PharaohV2Swap_WAVAX_to_BLACK() public {
        uint256 amountIn = 1e18; // 1 WAVAX

        deal(WAVAX, address(executor), amountIn);

        IPharaohV2Pair pair = IPharaohV2Pair(PAIR);

        assertEq(pair.token0(), WAVAX, "pair.token0 != WAVAX");
        assertEq(pair.token1(), BLACK, "pair.token1 != BLACK");

        IERC20 black = IERC20(BLACK);
        IERC20 wavax = IERC20(WAVAX);

        uint256 pairBlackBefore = black.balanceOf(PAIR);
        uint256 execBlackBefore = black.balanceOf(address(executor));
        uint256 execWavaxBefore = wavax.balanceOf(address(executor));

        uint256 expectedAmountOut = pair.getAmountOut(amountIn, WAVAX);

        bytes memory data = abi.encode(PAIR, WAVAX, BLACK);

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        assertEq(amountOut, expectedAmountOut, "amountOut != getAmountOut");

        uint256 pairBlackAfter = black.balanceOf(PAIR);
        uint256 execBlackAfter = black.balanceOf(address(executor));
        uint256 execWavaxAfter = wavax.balanceOf(address(executor));

        // Executor spent exactly amountIn WAVAX
        assertEq(execWavaxAfter, execWavaxBefore - amountIn, "executor WAVAX balance mismatch");
        // Executor received exactly amountOut BLACK
        assertEq(execBlackAfter, execBlackBefore + amountOut, "executor BLACK balance mismatch");

        // Pair sent out exactly amountOut BLACK. Not checking WAVAX, because fees are moved out of the pair.
        assertEq(pairBlackAfter, pairBlackBefore - amountOut, "pair BLACK balance mismatch");
    }
}
