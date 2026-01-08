// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

import {PharaohV3Executor} from "../../src/libraries/PharaohV3Executor.sol";
import {IPharaohV3Pool} from "../../src/interfaces/IPharaohV3Pool.sol";
import {IRamsesV2SwapCallback} from "../../src/interfaces/IRamsesV2SwapCallback.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @dev Simple wrapper so we can call the internal library function
///      and handle the Ramses/Pharaoh V3-style swap callback.
contract TestPharaohV3ExecutorWrapper is IRamsesV2SwapCallback {
    function execute(uint256 amountIn, address recipient, bytes memory data) external returns (uint256 amountOut) {
        return PharaohV3Executor.execute(amountIn, recipient, data);
    }

    /// @dev Pay the pool in `tokenIn` using the info from CallbackData.
    function ramsesV2SwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata data) external override {
        PharaohV3Executor.CallbackData memory info = abi.decode(data, (PharaohV3Executor.CallbackData));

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

contract PharaohV3ExecutorForkTest is Test {
    uint256 internal fork;

    // Avalanche C-Chain addresses
    address constant WAVAX = 0xB31f66AA3C1e785363F0875A1B74E27b85FD66c7;
    address constant USDC = 0xB97EF9Ef8734C71904D8002F8b6Bc66Dd9c48a6E;
    address constant POOL = 0xa20c959b19F114e9C2D81547734CdC1110bd773D;

    TestPharaohV3ExecutorWrapper internal executor;

    function setUp() public {
        fork = vm.createSelectFork(vm.envString("AVALANCHE_RPC_URL"));
        executor = new TestPharaohV3ExecutorWrapper();
    }

    function _assertPoolTokens() internal view {
        IPharaohV3Pool pool = IPharaohV3Pool(POOL);
        address t0 = pool.token0();
        address t1 = pool.token1();

        // We only require that the pair *is* WAVAX/USDC, order doesn't matter
        bool ok = (t0 == WAVAX && t1 == USDC) || (t0 == USDC && t1 == WAVAX);
        require(ok, "unexpected pool tokens");
    }

    function testFork_PharaohV3Swap_WAVAX_to_USDC() public {
        uint256 amountIn = 1e18; // 1 WAVAX

        _assertPoolTokens();

        // Fund the executor wrapper with WAVAX on the fork
        deal(WAVAX, address(executor), amountIn);

        IERC20 wavax = IERC20(WAVAX);
        IERC20 usdc = IERC20(USDC);

        uint256 poolUsdcBefore = usdc.balanceOf(POOL);
        uint256 execWavaxBefore = wavax.balanceOf(address(executor));
        uint256 execUsdcBefore = usdc.balanceOf(address(executor));

        // data = abi.encode(pool, tokenIn, tokenOut)
        bytes memory data = abi.encode(POOL, WAVAX, USDC);

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        assertGt(amountOut, 0, "amountOut should be > 0");

        uint256 poolUsdcAfter = usdc.balanceOf(POOL);
        uint256 execWavaxAfter = wavax.balanceOf(address(executor));
        uint256 execUsdcAfter = usdc.balanceOf(address(executor));

        // Executor spent exactly amountIn WAVAX
        assertEq(execWavaxAfter, execWavaxBefore - amountIn, "executor WAVAX balance mismatch");
        // Executor received exactly amountOut USDC
        assertEq(execUsdcAfter, execUsdcBefore + amountOut, "executor USDC balance mismatch");

        // Pool sent out exactly amountOut USDC
        assertEq(poolUsdcAfter, poolUsdcBefore - amountOut, "pool USDC balance mismatch");
    }

    function testFork_PharaohV3Swap_USDC_to_WAVAX() public {
        uint256 amountIn = 100e6; // 100 USDC (6 decimals)

        _assertPoolTokens();

        // Fund the executor wrapper with USDC on the fork
        deal(USDC, address(executor), amountIn);

        IERC20 wavax = IERC20(WAVAX);
        IERC20 usdc = IERC20(USDC);

        uint256 poolWavaxBefore = wavax.balanceOf(POOL);
        uint256 execWavaxBefore = wavax.balanceOf(address(executor));
        uint256 execUsdcBefore = usdc.balanceOf(address(executor));

        // data = abi.encode(pool, tokenIn, tokenOut)
        bytes memory data = abi.encode(POOL, USDC, WAVAX);

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        assertGt(amountOut, 0, "amountOut should be > 0");

        uint256 poolWavaxAfter = wavax.balanceOf(POOL);
        uint256 execWavaxAfter = wavax.balanceOf(address(executor));
        uint256 execUsdcAfter = usdc.balanceOf(address(executor));

        // Executor spent exactly amountIn USDC
        assertEq(execUsdcAfter, execUsdcBefore - amountIn, "executor USDC balance mismatch");
        // Executor received exactly amountOut WAVAX
        assertEq(execWavaxAfter, execWavaxBefore + amountOut, "executor WAVAX balance mismatch");

        // Pool sent out exactly amountOut WAVAX
        assertEq(poolWavaxAfter, poolWavaxBefore - amountOut, "pool WAVAX balance mismatch");
    }
}
