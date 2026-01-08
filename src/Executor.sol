// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ExecutorOwnable} from "./ExecutorOwnable.sol";
import {StepType} from "./libraries/StepType.sol";
import {UniswapV2Executor} from "./libraries/UniswapV2Executor.sol";
import {UniswapV3Executor} from "./libraries/UniswapV3Executor.sol";
import {BlackholeV2Executor} from "./libraries/BlackholeV2Executor.sol";
import {BlackholeV3Executor} from "./libraries/BlackholeV3Executor.sol";
import {PharaohV2Executor} from "./libraries/PharaohV2Executor.sol";
import {PharaohV3Executor} from "./libraries/PharaohV3Executor.sol";
import {PangolinV3Executor} from "./libraries/PangolinV3Executor.sol";
import {IUniswapV3SwapCallback} from "./interfaces/IUniswapV3SwapCallback.sol";
import {IAlgebraSwapCallback} from "./interfaces/IAlgebraSwapCallback.sol";
import {IPangolinV3SwapCallback} from "./interfaces/IPangolinV3SwapCallback.sol";
import {IRamsesV2SwapCallback} from "./interfaces/IRamsesV2SwapCallback.sol";

/// @title Arbitrage Executor
/// @notice Executes multi-step arbitrage routes atomically across different DEXes.
contract Executor is
    ExecutorOwnable,
    IUniswapV3SwapCallback,
    IAlgebraSwapCallback,
    IPangolinV3SwapCallback,
    IRamsesV2SwapCallback
{
    using SafeERC20 for IERC20;

    /// @notice A single step in a route.
    struct Step {
        uint8 stepType;
        bytes data;
    }

    /// @notice A complete arbitrage route.
    struct Route {
        uint256 amountIn; // The amountIn for the first step of the route
        address profitToken; // token used to measure profit (e.g., WAVAX)
        Step[] steps; // ordered list of steps to execute
    }

    struct V3CallbackContext {
        address tokenIn;
        address pool;
        bool inUse;
    }

    error EmptyRoute();
    error InvalidRouteStartToken();
    error InvalidRouteEndToken();
    error InsufficientInputBalance();
    error InvalidStepType();
    error InvalidRouteTokenFlow();
    error NoProfit();

    error V3CallbackNotInProgress();
    error V3CallbackInvalidSender();
    error V3CallbackTokenMismatch();
    error V3CallbackReentrancy();

    V3CallbackContext private v3CallbackContext;

    /// @notice Executes an arbitrage route atomically.
    /// @param route The arbitrage route to execute.
    /// @return profit The realized profit in units of `route.profitToken`.
    function executeRoute(Route calldata route) external onlyOwner returns (uint256 profit) {
        uint256 length = route.steps.length;
        if (length == 0) revert EmptyRoute();

        address profitToken = route.profitToken;
        IERC20 profitErc20 = IERC20(profitToken);

        (address firstTokenIn,) = decodeTokens(route.steps[0].data);
        if (firstTokenIn != route.profitToken) {
            revert InvalidRouteStartToken();
        }

        (, address lastTokenOut) = decodeTokens(route.steps[length - 1].data);
        if (lastTokenOut != route.profitToken) {
            revert InvalidRouteEndToken();
        }

        // Require that the executor actually has the input capital for this route.
        // Assumes that tokenIn is equal to the profitToken.
        uint256 balanceBefore = profitErc20.balanceOf(address(this));
        if (balanceBefore < route.amountIn) {
            revert InsufficientInputBalance();
        }

        uint256 amountIn = route.amountIn;
        address recipient = address(this);

        // Token-flow sanity check: tokenOut(i) must be tokenIn(i+1)
        address expectedNextTokenIn;

        for (uint256 i = 0; i < length; ++i) {
            Step calldata step = route.steps[i];

            (address stepTokenIn, address stepTokenOut) = decodeTokens(step.data);

            if (i > 0 && stepTokenIn != expectedNextTokenIn) {
                revert InvalidRouteTokenFlow();
            }

            expectedNextTokenIn = stepTokenOut;

            if (step.stepType == StepType.UNISWAP_V2) {
                amountIn = executeUniswapV2Step(amountIn, recipient, step.data);
            } else if (step.stepType == StepType.UNISWAP_V3) {
                amountIn = executeUniswapV3Step(amountIn, recipient, step.data);
            } else if (step.stepType == StepType.BLACKHOLE_V2) {
                amountIn = executeBlackholeV2Step(amountIn, recipient, step.data);
            } else if (step.stepType == StepType.BLACKHOLE_V3) {
                amountIn = executeBlackholeV3Step(amountIn, recipient, step.data);
            } else if (step.stepType == StepType.PHARAOH_V2) {
                amountIn = executePharaohV2Step(amountIn, recipient, step.data);
            } else if (step.stepType == StepType.PHARAOH_V3) {
                amountIn = executePharaohV3Step(amountIn, recipient, step.data);
            } else if (step.stepType == StepType.PANGOLIN_V3) {
                amountIn = executePangolinV3Step(amountIn, recipient, step.data);
            } else {
                revert InvalidStepType();
            }
        }

        uint256 balanceAfter = profitErc20.balanceOf(address(this));

        // Safe profit computation (no underflow):
        // - If balanceAfter <= balanceBefore, the route did not make money (or lost money).
        if (balanceAfter <= balanceBefore) {
            revert NoProfit();
        }

        profit = balanceAfter - balanceBefore;
    }

    function decodeTokens(bytes calldata data) internal pure returns (address tokenIn, address tokenOut) {
        // All step data are encoded as (address poolOrPair, address tokenIn, address tokenOut)
        (, tokenIn, tokenOut) = abi.decode(data, (address, address, address));
    }

    function executeUniswapV2Step(uint256 amountIn, address recipient, bytes calldata data)
        internal
        virtual
        returns (uint256 amountOut)
    {
        return UniswapV2Executor.execute(amountIn, recipient, data);
    }

    function executeUniswapV3Step(uint256 amountIn, address recipient, bytes calldata data)
        internal
        virtual
        returns (uint256 amountOut)
    {
        UniswapV3Executor.UniswapV3Step memory step = UniswapV3Executor.decode(data);

        setV3CallbackContext(step.tokenIn, step.pool);
        amountOut = UniswapV3Executor.execute(amountIn, recipient, data);
        clearV3CallbackContext();
    }

    function executeBlackholeV2Step(uint256 amountIn, address recipient, bytes calldata data)
        internal
        virtual
        returns (uint256 amountOut)
    {
        return BlackholeV2Executor.execute(amountIn, recipient, data);
    }

    function executeBlackholeV3Step(uint256 amountIn, address recipient, bytes calldata data)
        internal
        virtual
        returns (uint256 amountOut)
    {
        BlackholeV3Executor.BlackholeV3Step memory step = BlackholeV3Executor.decode(data);

        setV3CallbackContext(step.tokenIn, step.pool);
        amountOut = BlackholeV3Executor.execute(amountIn, recipient, data);
        clearV3CallbackContext();
    }

    function executePharaohV2Step(uint256 amountIn, address recipient, bytes calldata data)
        internal
        virtual
        returns (uint256 amountOut)
    {
        return PharaohV2Executor.execute(amountIn, recipient, data);
    }

    function executePharaohV3Step(uint256 amountIn, address recipient, bytes calldata data)
        internal
        virtual
        returns (uint256 amountOut)
    {
        PharaohV3Executor.PharaohV3Step memory step = PharaohV3Executor.decode(data);

        setV3CallbackContext(step.tokenIn, step.pool);
        amountOut = PharaohV3Executor.execute(amountIn, recipient, data);
        clearV3CallbackContext();
    }

    function executePangolinV3Step(uint256 amountIn, address recipient, bytes calldata data)
        internal
        virtual
        returns (uint256 amountOut)
    {
        PangolinV3Executor.PangolinV3Step memory step = PangolinV3Executor.decode(data);

        setV3CallbackContext(step.tokenIn, step.pool);
        amountOut = PangolinV3Executor.execute(amountIn, recipient, data);
        clearV3CallbackContext();
    }

    /// @dev Called by any supported Uniswap V3-style pool during swap.
    function uniswapV3SwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata data) external override {
        if (!v3CallbackContext.inUse) {
            revert V3CallbackNotInProgress();
        }

        UniswapV3Executor.CallbackData memory info = abi.decode(data, (UniswapV3Executor.CallbackData));
        if (info.tokenIn != v3CallbackContext.tokenIn) {
            revert V3CallbackTokenMismatch();
        }

        handleV3Callback(amount0Delta, amount1Delta);
    }

    function algebraSwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata data) external override {
        if (!v3CallbackContext.inUse) {
            revert V3CallbackNotInProgress();
        }

        BlackholeV3Executor.CallbackData memory info = abi.decode(data, (BlackholeV3Executor.CallbackData));
        if (info.tokenIn != v3CallbackContext.tokenIn) {
            revert V3CallbackTokenMismatch();
        }

        handleV3Callback(amount0Delta, amount1Delta);
    }

    function ramsesV2SwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata data) external override {
        if (!v3CallbackContext.inUse) {
            revert V3CallbackNotInProgress();
        }

        PharaohV3Executor.CallbackData memory info = abi.decode(data, (PharaohV3Executor.CallbackData));
        if (info.tokenIn != v3CallbackContext.tokenIn) {
            revert V3CallbackTokenMismatch();
        }

        handleV3Callback(amount0Delta, amount1Delta);
    }

    function pangolinv3SwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata data) external override {
        if (!v3CallbackContext.inUse) {
            revert V3CallbackNotInProgress();
        }

        PangolinV3Executor.CallbackData memory info = abi.decode(data, (PangolinV3Executor.CallbackData));
        if (info.tokenIn != v3CallbackContext.tokenIn) {
            revert V3CallbackTokenMismatch();
        }

        handleV3Callback(amount0Delta, amount1Delta);
    }

    function handleV3Callback(int256 amount0Delta, int256 amount1Delta) internal {
        if (!v3CallbackContext.inUse) {
            // No V3 swap is in progress, but someone called the callback
            revert V3CallbackNotInProgress();
        }

        if (msg.sender != v3CallbackContext.pool) {
            // Callback is coming from an unexpected pool
            revert V3CallbackInvalidSender();
        }

        uint256 amountToPay;
        if (amount0Delta > 0) {
            amountToPay = uint256(amount0Delta);
        } else if (amount1Delta > 0) {
            amountToPay = uint256(amount1Delta);
        } else {
            return; // nothing to pay
        }

        IERC20(v3CallbackContext.tokenIn).safeTransfer(msg.sender, amountToPay);
    }

    function setV3CallbackContext(address tokenIn, address pool) internal {
        if (v3CallbackContext.inUse) {
            // We don't support nested / re-entrant V3 swaps
            revert V3CallbackReentrancy();
        }

        v3CallbackContext = V3CallbackContext({tokenIn: tokenIn, pool: pool, inUse: true});
    }

    function clearV3CallbackContext() internal {
        delete v3CallbackContext;
    }

    /// @notice Withdraw a specific amount of an ERC20 token to a given address.
    /// @dev Only callable by the owner.
    function withdrawToken(address token, address to, uint256 amount) external onlyOwner {
        IERC20(token).safeTransfer(to, amount);
    }

    /// @notice Withdraw the entire balance of an ERC20 token to a given address.
    /// @dev Only callable by the owner.
    function sweepToken(address token, address to) external onlyOwner {
        uint256 balance = IERC20(token).balanceOf(address(this));
        IERC20(token).safeTransfer(to, balance);
    }
}
