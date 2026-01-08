// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IPangolinV3Pool} from "../interfaces/IPangolinV3Pool.sol";

library PangolinV3Executor {
    error InvalidTokens();
    error InsufficientInputAmount();

    /// @dev Packed data layout for a Pangolin V3 step:
    /// abi.encode(
    ///   pool, tokenIn, tokenOut
    /// )
    struct PangolinV3Step {
        address pool;
        address tokenIn;
        address tokenOut;
    }

    /// @dev Data passed down to the callback so the executor knows which token to pay.
    struct CallbackData {
        address tokenIn;
    }

    // Uniswap/Algebra-style sqrt price bounds (no-limit defaults)
    uint160 internal constant MIN_SQRT_RATIO = 4295128740;
    uint160 internal constant MAX_SQRT_RATIO = 1461446703485210103287273052203988822378723970341;

    function decode(bytes memory data) internal pure returns (PangolinV3Step memory step) {
        (step.pool, step.tokenIn, step.tokenOut) = abi.decode(data, (address, address, address));
    }

    /// @dev Executes a Pangolin V3-style swap using the encoded step data.
    /// The executor contract is assumed to already hold `amountIn` of `tokenIn`.
    /// Returns the amount of `tokenOut` received.
    function execute(uint256 amountIn, address recipient, bytes memory data) internal returns (uint256 amountOut) {
        if (amountIn == 0) revert InsufficientInputAmount();

        PangolinV3Step memory step = decode(data);
        IPangolinV3Pool pool = IPangolinV3Pool(step.pool);

        bool zeroForOne;
        {
            address token0 = pool.token0();
            address token1 = pool.token1();

            if (step.tokenIn == token0 && step.tokenOut == token1) {
                zeroForOne = true;
            } else if (step.tokenIn == token1 && step.tokenOut == token0) {
                zeroForOne = false;
            } else {
                revert InvalidTokens();
            }
        }

        // Default price limit; canonical Uniswap/Algebra bounds
        uint160 sqrtPriceLimitX96 = zeroForOne ? MIN_SQRT_RATIO : MAX_SQRT_RATIO;

        bytes memory callbackData = abi.encode(CallbackData({tokenIn: step.tokenIn}));

        (int256 amount0Delta, int256 amount1Delta) =
            pool.swap(recipient, zeroForOne, int256(amountIn), sqrtPriceLimitX96, callbackData);

        // For exact input:
        // - zeroForOne: amount0Delta > 0 (paid in), amount1Delta < 0 (received)
        // - oneForZero: amount1Delta > 0 (paid in), amount0Delta < 0 (received)
        if (zeroForOne) {
            amountOut = uint256(-amount1Delta);
        } else {
            amountOut = uint256(-amount0Delta);
        }
    }
}
