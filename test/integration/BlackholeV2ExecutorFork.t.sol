// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

import {BlackholeV2Executor} from "../../src/libraries/BlackholeV2Executor.sol";
import {IBlackholeV2Pair} from "../../src/interfaces/IBlackholeV2Pair.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @dev Simple wrapper so we can call the internal library function.
contract TestBlackholeV2ExecutorWrapper {
    function execute(uint256 amountIn, address recipient, bytes memory data) external returns (uint256 amountOut) {
        return BlackholeV2Executor.execute(amountIn, recipient, data);
    }
}

contract BlackholeV2ExecutorForkTest is Test {
    uint256 internal fork;

    // Avalanche C chain addresses
    address constant WETH = 0x49D5c2BdFfac6CE2BFdB6640F4F80f226bc10bAB;
    address constant WAVAX = 0xB31f66AA3C1e785363F0875A1B74E27b85FD66c7;
    address constant PAIR = 0x737F1cab9CD97c40BBe4D59c85b0d2C1fdBaA37D;

    TestBlackholeV2ExecutorWrapper internal executor;

    function setUp() public {
        fork = vm.createSelectFork(vm.envString("AVALANCHE_RPC_URL"));
        executor = new TestBlackholeV2ExecutorWrapper();
    }

    function testFork_BlackholeV2Swap_WETH_to_WAVAX() public {
        uint256 amountIn = 1e15; // 0.001 WETH

        // Fund the executor wrapper with WETH on the fork
        deal(WETH, address(executor), amountIn);

        IBlackholeV2Pair pair = IBlackholeV2Pair(PAIR);

        // Sanity checks: token0/token1 match what we expect
        assertEq(pair.token0(), WETH, "pair.token0 != WETH");
        assertEq(pair.token1(), WAVAX, "pair.token1 != WAVAX");

        IERC20 weth = IERC20(WETH);
        IERC20 wavax = IERC20(WAVAX);

        uint256 pairWavaxBefore = wavax.balanceOf(PAIR);
        uint256 execWethBefore = weth.balanceOf(address(executor));
        uint256 execWavaxBefore = wavax.balanceOf(address(executor));

        // Verwachte output via on-chain pricing
        uint256 expectedAmountOut = pair.getAmountOut(amountIn, WETH);

        // data = abi.encode(pair, tokenIn, tokenOut)
        bytes memory data = abi.encode(PAIR, WETH, WAVAX);

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        assertEq(amountOut, expectedAmountOut, "amountOut != getAmountOut");

        uint256 pairWavaxAfter = wavax.balanceOf(PAIR);
        uint256 execWethAfter = weth.balanceOf(address(executor));
        uint256 execWavaxAfter = wavax.balanceOf(address(executor));

        // Executor spent exactly amountIn WETH
        assertEq(execWethAfter, execWethBefore - amountIn, "executor WETH balance mismatch");
        // Executor received exactly amountOut WAVAX
        assertEq(execWavaxAfter, execWavaxBefore + amountOut, "executor WAVAX balance mismatch");

        // Pair sent out exactly amountOut WAVAX. Not checking WETH, because fees are moved out of the pair.
        assertEq(pairWavaxAfter, pairWavaxBefore - amountOut, "pair WAVAX balance mismatch");
    }

    function testFork_BlackholeV2Swap_WAVAX_to_WETH() public {
        uint256 amountIn = 1e18; // 1 WAVAX

        deal(WAVAX, address(executor), amountIn);

        IBlackholeV2Pair pair = IBlackholeV2Pair(PAIR);

        assertEq(pair.token0(), WETH, "pair.token0 != WETH");
        assertEq(pair.token1(), WAVAX, "pair.token1 != WAVAX");

        IERC20 weth = IERC20(WETH);
        IERC20 wavax = IERC20(WAVAX);

        uint256 pairWethBefore = weth.balanceOf(PAIR);
        uint256 execWethBefore = weth.balanceOf(address(executor));
        uint256 execWavaxBefore = wavax.balanceOf(address(executor));

        uint256 expectedAmountOut = pair.getAmountOut(amountIn, WAVAX);

        bytes memory data = abi.encode(PAIR, WAVAX, WETH);

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        assertEq(amountOut, expectedAmountOut, "amountOut != getAmountOut");

        uint256 pairWethAfter = weth.balanceOf(PAIR);
        uint256 execWethAfter = weth.balanceOf(address(executor));
        uint256 execWavaxAfter = wavax.balanceOf(address(executor));

        // Executor spent exactly amountIn WAVAX
        assertEq(execWavaxAfter, execWavaxBefore - amountIn, "executor WAVAX balance mismatch");
        // Executor received exactly amountOut WETH
        assertEq(execWethAfter, execWethBefore + amountOut, "executor WETH balance mismatch");

        // Pair sent out exactly amountOut WETH. Not checking WAVAX, because fees are moved out of the pair.
        assertEq(pairWethAfter, pairWethBefore - amountOut, "pair WETH balance mismatch");
    }
}
