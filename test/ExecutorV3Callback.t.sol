// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

import {Executor} from "../src/Executor.sol";
import {MockERC20} from "./mocks/MockERC20.sol";

import {UniswapV3Executor} from "../src/libraries/UniswapV3Executor.sol";
import {BlackholeV3Executor} from "../src/libraries/BlackholeV3Executor.sol";
import {PharaohV3Executor} from "../src/libraries/PharaohV3Executor.sol";
import {PangolinV3Executor} from "../src/libraries/PangolinV3Executor.sol";

contract TestableExecutor is Executor {
    // Thin wrapper around the internal context setter, only for testing.
    function setV3ContextForTest(address tokenIn, address pool) external {
        setV3CallbackContext(tokenIn, pool);
    }
}

contract ExecutorV3CallbackTest is Test {
    TestableExecutor internal executor;
    MockERC20 internal tokenIn;

    address internal constant UNISWAP_POOL = address(0x1111);
    address internal constant ALGEBRA_POOL = address(0x2222);
    address internal constant PHARAOH_POOL = address(0x3333);
    address internal constant PANGOLIN_POOL = address(0x4444);

    function setUp() public {
        executor = new TestableExecutor();
        tokenIn = new MockERC20("TokenIn", "TIN", 18);
    }

    // --- HAPPY PATHS ---

    function testUniswapV3CallbackHappyPath() public {
        uint256 amountToPay = 1 ether;

        tokenIn.mint(address(executor), amountToPay);

        executor.setV3ContextForTest(address(tokenIn), UNISWAP_POOL);

        UniswapV3Executor.CallbackData memory info = UniswapV3Executor.CallbackData({tokenIn: address(tokenIn)});
        bytes memory data = abi.encode(info);

        uint256 execBefore = tokenIn.balanceOf(address(executor));
        uint256 poolBefore = tokenIn.balanceOf(UNISWAP_POOL);

        vm.prank(UNISWAP_POOL);
        executor.uniswapV3SwapCallback(int256(amountToPay), int256(0), data);

        uint256 execAfter = tokenIn.balanceOf(address(executor));
        uint256 poolAfter = tokenIn.balanceOf(UNISWAP_POOL);

        assertEq(execAfter, execBefore - amountToPay, "executor balance not debited");
        assertEq(poolAfter, poolBefore + amountToPay, "pool balance not credited");
    }

    function testBlackholeV3CallbackHappyPath() public {
        uint256 amountToPay = 1 ether;
        tokenIn.mint(address(executor), amountToPay);

        executor.setV3ContextForTest(address(tokenIn), ALGEBRA_POOL);

        BlackholeV3Executor.CallbackData memory info = BlackholeV3Executor.CallbackData({tokenIn: address(tokenIn)});
        bytes memory data = abi.encode(info);

        uint256 execBefore = tokenIn.balanceOf(address(executor));
        uint256 poolBefore = tokenIn.balanceOf(ALGEBRA_POOL);

        vm.prank(ALGEBRA_POOL);
        executor.algebraSwapCallback(int256(amountToPay), int256(0), data);

        uint256 execAfter = tokenIn.balanceOf(address(executor));
        uint256 poolAfter = tokenIn.balanceOf(ALGEBRA_POOL);

        assertEq(execAfter, execBefore - amountToPay, "executor balance not debited");
        assertEq(poolAfter, poolBefore + amountToPay, "pool balance not credited");
    }

    function testPharaohV3CallbackHappyPath() public {
        uint256 amountToPay = 1 ether;
        tokenIn.mint(address(executor), amountToPay);

        executor.setV3ContextForTest(address(tokenIn), PHARAOH_POOL);

        PharaohV3Executor.CallbackData memory info = PharaohV3Executor.CallbackData({tokenIn: address(tokenIn)});
        bytes memory data = abi.encode(info);

        uint256 execBefore = tokenIn.balanceOf(address(executor));
        uint256 poolBefore = tokenIn.balanceOf(PHARAOH_POOL);

        vm.prank(PHARAOH_POOL);
        executor.ramsesV2SwapCallback(int256(amountToPay), int256(0), data);

        uint256 execAfter = tokenIn.balanceOf(address(executor));
        uint256 poolAfter = tokenIn.balanceOf(PHARAOH_POOL);

        assertEq(execAfter, execBefore - amountToPay, "executor balance not debited");
        assertEq(poolAfter, poolBefore + amountToPay, "pool balance not credited");
    }

    function testPangolinV3CallbackHappyPath() public {
        uint256 amountToPay = 1 ether;
        tokenIn.mint(address(executor), amountToPay);

        executor.setV3ContextForTest(address(tokenIn), PANGOLIN_POOL);

        PangolinV3Executor.CallbackData memory info = PangolinV3Executor.CallbackData({tokenIn: address(tokenIn)});
        bytes memory data = abi.encode(info);

        uint256 execBefore = tokenIn.balanceOf(address(executor));
        uint256 poolBefore = tokenIn.balanceOf(PANGOLIN_POOL);

        vm.prank(PANGOLIN_POOL);
        executor.pangolinv3SwapCallback(int256(amountToPay), int256(0), data);

        uint256 execAfter = tokenIn.balanceOf(address(executor));
        uint256 poolAfter = tokenIn.balanceOf(PANGOLIN_POOL);

        assertEq(execAfter, execBefore - amountToPay, "executor balance not debited");
        assertEq(poolAfter, poolBefore + amountToPay, "pool balance not credited");
    }

    // --- ERROR PATHS ---

    function testUniswapV3CallbackRevertNotInProgress() public {
        // No context set -> inUse == false
        UniswapV3Executor.CallbackData memory info = UniswapV3Executor.CallbackData({tokenIn: address(tokenIn)});
        bytes memory data = abi.encode(info);

        vm.prank(UNISWAP_POOL);
        vm.expectRevert(Executor.V3CallbackNotInProgress.selector);
        executor.uniswapV3SwapCallback(int256(1), int256(0), data);
    }

    function testUniswapV3CallbackRevertInvalidSender() public {
        uint256 amountToPay = 1 ether;
        tokenIn.mint(address(executor), amountToPay);

        // Context expects UNISWAP_POOL as the caller
        executor.setV3ContextForTest(address(tokenIn), UNISWAP_POOL);

        UniswapV3Executor.CallbackData memory info = UniswapV3Executor.CallbackData({tokenIn: address(tokenIn)});
        bytes memory data = abi.encode(info);

        // Simulate wrong pool calling back
        address wrongSender = address(0xDEAD);
        vm.prank(wrongSender);
        vm.expectRevert(Executor.V3CallbackInvalidSender.selector);
        executor.uniswapV3SwapCallback(int256(amountToPay), int256(0), data);
    }

    function testUniswapV3CallbackRevertTokenMismatch() public {
        // Use two different tokens to force mismatch
        MockERC20 otherToken = new MockERC20("Other", "OTH", 18);

        // Context expects tokenIn = tokenIn
        executor.setV3ContextForTest(address(tokenIn), UNISWAP_POOL);

        // Callback data lies about tokenIn
        UniswapV3Executor.CallbackData memory info = UniswapV3Executor.CallbackData({tokenIn: address(otherToken)});
        bytes memory data = abi.encode(info);

        vm.prank(UNISWAP_POOL);
        vm.expectRevert(Executor.V3CallbackTokenMismatch.selector);
        executor.uniswapV3SwapCallback(int256(1), int256(0), data);
    }

    function testV3ContextRevertReentrancy() public {
        executor.setV3ContextForTest(address(tokenIn), UNISWAP_POOL);

        // Second set while still inUse should revert
        vm.expectRevert(Executor.V3CallbackReentrancy.selector);
        executor.setV3ContextForTest(address(tokenIn), UNISWAP_POOL);
    }
}
