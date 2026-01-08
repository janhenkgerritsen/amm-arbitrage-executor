// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

import {UniswapV3Executor} from "../../src/libraries/UniswapV3Executor.sol";
import {IUniswapV3Pool} from "../../src/interfaces/IUniswapV3Pool.sol";
import {IUniswapV3SwapCallback} from "../../src/interfaces/IUniswapV3SwapCallback.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @dev Simple wrapper so we can call the internal library function
///      and handle the Uniswap V3 callback.
contract TestUniswapV3ExecutorWrapper is IUniswapV3SwapCallback {
    function execute(uint256 amountIn, address recipient, bytes memory data) external returns (uint256 amountOut) {
        return UniswapV3Executor.execute(amountIn, recipient, data);
    }

    /// @dev Pay the pool in `tokenIn` using the info from CallbackData.
    function uniswapV3SwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata data) external override {
        UniswapV3Executor.CallbackData memory info = abi.decode(data, (UniswapV3Executor.CallbackData));

        uint256 amountToPay;
        if (amount0Delta > 0) {
            amountToPay = uint256(amount0Delta);
        } else if (amount1Delta > 0) {
            amountToPay = uint256(amount1Delta);
        } else {
            return; // nothing to pay
        }

        IERC20(info.tokenIn).transfer(msg.sender, amountToPay);
    }
}

contract UniswapV3ExecutorForkTest is Test {
    uint256 internal fork;

    // Avalanche C-Chain addresses
    address constant WETH = 0x49D5c2BdFfac6CE2BFdB6640F4F80f226bc10bAB;
    address constant WAVAX = 0xB31f66AA3C1e785363F0875A1B74E27b85FD66c7;
    address constant POOL = 0x7b602f98D71715916E7c963f51bfEbC754aDE2d0;

    TestUniswapV3ExecutorWrapper internal executor;

    function setUp() public {
        fork = vm.createSelectFork(vm.envString("AVALANCHE_RPC_URL"));
        executor = new TestUniswapV3ExecutorWrapper();
    }

    function testFork_UniswapV3Swap_WETH_to_WAVAX() public {
        uint256 amountIn = 1e15; // 0.001 WETH

        // Fund the executor wrapper with WETH on the fork
        deal(WETH, address(executor), amountIn);

        IUniswapV3Pool pool = IUniswapV3Pool(POOL);

        // Sanity checks: token0/token1 match what we expect
        assertEq(pool.token0(), WETH, "pool.token0 != WETH");
        assertEq(pool.token1(), WAVAX, "pool.token1 != WAVAX");

        IERC20 weth = IERC20(WETH);
        IERC20 wavax = IERC20(WAVAX);

        uint256 poolWethBefore = weth.balanceOf(POOL);
        uint256 poolWavaxBefore = wavax.balanceOf(POOL);
        uint256 execWethBefore = weth.balanceOf(address(executor));
        uint256 execWavaxBefore = wavax.balanceOf(address(executor));

        // data = abi.encode(pool, tokenIn, tokenOut)
        bytes memory data = abi.encode(POOL, WETH, WAVAX);

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        assertGt(amountOut, 0, "amountOut should be > 0");

        uint256 poolWethAfter = weth.balanceOf(POOL);
        uint256 poolWavaxAfter = wavax.balanceOf(POOL);
        uint256 execWethAfter = weth.balanceOf(address(executor));
        uint256 execWavaxAfter = wavax.balanceOf(address(executor));

        // Executor spent exactly amountIn WETH
        assertEq(execWethAfter, execWethBefore - amountIn, "executor WETH balance mismatch");
        // Executor received exactly amountOut WAVAX
        assertEq(execWavaxAfter, execWavaxBefore + amountOut, "executor WAVAX balance mismatch");

        // Pool got amountIn WETH and sent out amountOut WAVAX
        assertEq(poolWethAfter, poolWethBefore + amountIn, "pool WETH balance mismatch");
        assertEq(poolWavaxAfter, poolWavaxBefore - amountOut, "pool WAVAX balance mismatch");
    }

    function testFork_UniswapV3Swap_WAVAX_to_WETH() public {
        uint256 amountIn = 1e18; // 1 WAVAX

        // Fund the executor wrapper with WAVAX
        deal(WAVAX, address(executor), amountIn);

        IUniswapV3Pool pool = IUniswapV3Pool(POOL);

        // Sanity checks
        assertEq(pool.token0(), WETH, "pool.token0 != WETH");
        assertEq(pool.token1(), WAVAX, "pool.token1 != WAVAX");

        IERC20 weth = IERC20(WETH);
        IERC20 wavax = IERC20(WAVAX);

        uint256 poolWethBefore = weth.balanceOf(POOL);
        uint256 poolWavaxBefore = wavax.balanceOf(POOL);
        uint256 execWethBefore = weth.balanceOf(address(executor));
        uint256 execWavaxBefore = wavax.balanceOf(address(executor));

        // data = abi.encode(pool, tokenIn, tokenOut)
        bytes memory data = abi.encode(POOL, WAVAX, WETH);

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        assertGt(amountOut, 0, "amountOut should be > 0");

        uint256 poolWethAfter = weth.balanceOf(POOL);
        uint256 poolWavaxAfter = wavax.balanceOf(POOL);
        uint256 execWethAfter = weth.balanceOf(address(executor));
        uint256 execWavaxAfter = wavax.balanceOf(address(executor));

        // Executor spent exactly amountIn WAVAX
        assertEq(execWavaxAfter, execWavaxBefore - amountIn, "executor WAVAX balance mismatch");
        // Executor received exactly amountOut WETH
        assertEq(execWethAfter, execWethBefore + amountOut, "executor WETH balance mismatch");

        // Pool got amountIn WAVAX and sent out amountOut WETH
        assertEq(poolWavaxAfter, poolWavaxBefore + amountIn, "pool WAVAX balance mismatch");
        assertEq(poolWethAfter, poolWethBefore - amountOut, "pool WETH balance mismatch");
    }
}
