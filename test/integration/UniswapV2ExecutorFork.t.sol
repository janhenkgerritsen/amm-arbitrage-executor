// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

import {UniswapV2Executor} from "../../src/libraries/UniswapV2Executor.sol";
import {IUniswapV2Pair} from "../../src/interfaces/IUniswapV2Pair.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @dev Simple wrapper so we can call the internal library function.
contract TestUniswapV2ExecutorWrapper {
    function execute(uint256 amountIn, address recipient, bytes memory data) external returns (uint256 amountOut) {
        return UniswapV2Executor.execute(amountIn, recipient, data);
    }
}

contract UniswapV2ExecutorForkTest is Test {
    uint256 internal fork;

    // Ethereum mainnet addresses
    address constant WETH = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
    address constant USDT = 0xdAC17F958D2ee523a2206206994597C13D831ec7;
    address constant PAIR = 0x0d4a11d5EEaaC28EC3F61d100daF4d40471f1852;

    TestUniswapV2ExecutorWrapper internal executor;

    function setUp() public {
        fork = vm.createSelectFork(vm.envString("MAINNET_RPC_URL"));

        executor = new TestUniswapV2ExecutorWrapper();
    }

    function testFork_UniswapV2Swap_WETH_to_USDT() public {
        uint256 amountIn = 1e15; // 0.001 WETH

        // Fund the executor wrapper with WETH on the fork
        deal(WETH, address(executor), amountIn);

        IUniswapV2Pair pair = IUniswapV2Pair(PAIR);

        // Sanity checks: token0/token1 match what we expect
        assertEq(pair.token0(), WETH, "pair.token0 != WETH");
        assertEq(pair.token1(), USDT, "pair.token1 != USDT");

        IERC20 weth = IERC20(WETH);
        IERC20 usdt = IERC20(USDT);

        uint256 pairWethBefore = weth.balanceOf(PAIR);
        uint256 pairUsdtBefore = usdt.balanceOf(PAIR);
        uint256 execWethBefore = weth.balanceOf(address(executor));
        uint256 execUsdtBefore = usdt.balanceOf(address(executor));

        // data = abi.encode(pair, tokenIn, tokenOut)
        bytes memory data = abi.encode(PAIR, WETH, USDT);

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        assertGt(amountOut, 0, "amountOut should be > 0");

        uint256 pairWethAfter = weth.balanceOf(PAIR);
        uint256 pairUsdtAfter = usdt.balanceOf(PAIR);
        uint256 execWethAfter = weth.balanceOf(address(executor));
        uint256 execUsdtAfter = usdt.balanceOf(address(executor));

        // Executor spent exactly amountIn WETH
        assertEq(execWethAfter, execWethBefore - amountIn, "executor WETH balance mismatch");
        // Executor received exactly amountOut USDT
        assertEq(execUsdtAfter, execUsdtBefore + amountOut, "executor USDT balance mismatch");

        // Pair got amountIn WETH and sent out amountOut USDT
        assertEq(pairWethAfter, pairWethBefore + amountIn, "pair WETH balance mismatch");
        assertEq(pairUsdtAfter, pairUsdtBefore - amountOut, "pair USDT balance mismatch");
    }

    function testFork_UniswapV2Swap_USDT_to_WETH() public {
        uint256 amountIn = 100 * 1e6; // 100 USDT (6 decimals)

        // Fund the executor wrapper with USDT on the fork
        deal(USDT, address(executor), amountIn);

        IUniswapV2Pair pair = IUniswapV2Pair(PAIR);

        // Sanity checks: token0/token1 match what we expect
        assertEq(pair.token0(), WETH, "pair.token0 != WETH");
        assertEq(pair.token1(), USDT, "pair.token1 != USDT");

        IERC20 weth = IERC20(WETH);
        IERC20 usdt = IERC20(USDT);

        uint256 pairWethBefore = weth.balanceOf(PAIR);
        uint256 pairUsdtBefore = usdt.balanceOf(PAIR);
        uint256 execWethBefore = weth.balanceOf(address(executor));
        uint256 execUsdtBefore = usdt.balanceOf(address(executor));

        // data = abi.encode(pair, tokenIn, tokenOut)
        bytes memory data = abi.encode(PAIR, USDT, WETH);

        uint256 amountOut = executor.execute(amountIn, address(executor), data);

        assertGt(amountOut, 0, "amountOut should be > 0");

        uint256 pairWethAfter = weth.balanceOf(PAIR);
        uint256 pairUsdtAfter = usdt.balanceOf(PAIR);
        uint256 execWethAfter = weth.balanceOf(address(executor));
        uint256 execUsdtAfter = usdt.balanceOf(address(executor));

        // Executor spent exactly amountIn USDT
        assertEq(execUsdtAfter, execUsdtBefore - amountIn, "executor USDT balance mismatch");
        // Executor received exactly amountOut WETH
        assertEq(execWethAfter, execWethBefore + amountOut, "executor WETH balance mismatch");

        // Pair got amountIn USDT and sent out amountOut WETH
        assertEq(pairUsdtAfter, pairUsdtBefore + amountIn, "pair USDT balance mismatch");
        assertEq(pairWethAfter, pairWethBefore - amountOut, "pair WETH balance mismatch");
    }
}
