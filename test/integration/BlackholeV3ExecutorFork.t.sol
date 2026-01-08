// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

import {BlackholeV3Executor} from "../../src/libraries/BlackholeV3Executor.sol";
import {IAlgebraPool} from "../../src/interfaces/IAlgebraPool.sol";
import {IAlgebraSwapCallback} from "../../src/interfaces/IAlgebraSwapCallback.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @dev Simple wrapper so we can call the internal library function
///      and handle the Algebra swap callback.
contract TestBlackholeV3ExecutorWrapper is IAlgebraSwapCallback {
    function execute(uint256 amountIn, address recipient, bytes memory data) external returns (uint256 amountOut) {
        return BlackholeV3Executor.execute(amountIn, recipient, data);
    }

    /// @dev Pay the pool in `tokenIn` using the info from CallbackData.
    function algebraSwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata data) external override {
        BlackholeV3Executor.CallbackData memory info = abi.decode(data, (BlackholeV3Executor.CallbackData));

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

contract BlackholeV3ExecutorForkTest is Test {
    uint256 internal fork;

    // Avalanche C-Chain addresses
    address constant WETH = 0x49D5c2BdFfac6CE2BFdB6640F4F80f226bc10bAB;
    address constant WAVAX = 0xB31f66AA3C1e785363F0875A1B74E27b85FD66c7;
    address constant POOL = 0x5E128EbC09C918DDAE3Ca1668d4EE9527dc00D78;

    TestBlackholeV3ExecutorWrapper internal executor;

    function setUp() public {
        fork = vm.createSelectFork(vm.envString("AVALANCHE_RPC_URL"));
        executor = new TestBlackholeV3ExecutorWrapper();
    }

    function _assertPoolTokens() internal view {
        IAlgebraPool pool = IAlgebraPool(POOL);
        address t0 = pool.token0();
        address t1 = pool.token1();

        // We only require that the pair *is* WETH/WAVAX, order doesn't matter
        bool ok = (t0 == WETH && t1 == WAVAX) || (t0 == WAVAX && t1 == WETH);

        require(ok, "unexpected pool tokens");
    }

    function testFork_BlackholeV3Swap_WETH_to_WAVAX() public {
        uint256 amountIn = 1e15; // 0.001 WETH

        _assertPoolTokens();

        // Fund the executor wrapper with WETH on the fork
        deal(WETH, address(executor), amountIn);

        IERC20 weth = IERC20(WETH);
        IERC20 wavax = IERC20(WAVAX);

        uint256 poolWavaxBefore = wavax.balanceOf(POOL);
        uint256 execWethBefore = weth.balanceOf(address(executor));
        uint256 execWavaxBefore = wavax.balanceOf(address(executor));

        // data = abi.encode(pool, tokenIn, tokenOut)
        bytes memory data = abi.encode(POOL, WETH, WAVAX);

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        assertGt(amountOut, 0, "amountOut should be > 0");

        uint256 poolWavaxAfter = wavax.balanceOf(POOL);
        uint256 execWethAfter = weth.balanceOf(address(executor));
        uint256 execWavaxAfter = wavax.balanceOf(address(executor));

        // Executor spent exactly amountIn WETH
        assertEq(execWethAfter, execWethBefore - amountIn, "executor WETH balance mismatch");
        // Executor received exactly amountOut WAVAX
        assertEq(execWavaxAfter, execWavaxBefore + amountOut, "executor WAVAX balance mismatch");

        // Pair sent out exactly amountOut WAVAX. Not checking WETH, because fees are moved out of the pair.
        assertEq(poolWavaxAfter, poolWavaxBefore - amountOut, "pool WAVAX balance mismatch");
    }

    function testFork_BlackholeV3Swap_WAVAX_to_WETH() public {
        uint256 amountIn = 1e18; // 1 WAVAX

        _assertPoolTokens();

        // Fund the executor wrapper with WAVAX
        deal(WAVAX, address(executor), amountIn);

        IERC20 weth = IERC20(WETH);
        IERC20 wavax = IERC20(WAVAX);

        uint256 poolWethBefore = weth.balanceOf(POOL);
        uint256 execWethBefore = weth.balanceOf(address(executor));
        uint256 execWavaxBefore = wavax.balanceOf(address(executor));

        // data = abi.encode(pool, tokenIn, tokenOut)
        bytes memory data = abi.encode(POOL, WAVAX, WETH);

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        assertGt(amountOut, 0, "amountOut should be > 0");

        uint256 poolWethAfter = weth.balanceOf(POOL);
        uint256 execWethAfter = weth.balanceOf(address(executor));
        uint256 execWavaxAfter = wavax.balanceOf(address(executor));

        // Executor spent exactly amountIn WAVAX
        assertEq(execWavaxAfter, execWavaxBefore - amountIn, "executor WAVAX balance mismatch");
        // Executor received exactly amountOut WETH
        assertEq(execWethAfter, execWethBefore + amountOut, "executor WETH balance mismatch");

        // Pair sent out exactly amountOut WETH. Not checking WAVAX, because fees are moved out of the pair.
        assertEq(poolWethAfter, poolWethBefore - amountOut, "pool WETH balance mismatch");
    }
}
