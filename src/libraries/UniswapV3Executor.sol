// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {IUniswapV3Pool} from "../interfaces/IUniswapV3Pool.sol";

library UniswapV3Executor {
    using SafeERC20 for IERC20;

    error InvalidTokens();
    error InsufficientInputAmount();

    /// @dev Packed data layout for a Uniswap V3 step:
    /// abi.encode(
    ///   pool, tokenIn, tokenOut
    /// )
    struct UniswapV3Step {
        address pool;
        address tokenIn;
        address tokenOut;
    }

    /// @dev Data passed down to the callback so the executor knows which token to pay.
    struct CallbackData {
        address tokenIn;
    }

    // Algebra / Uniswap-style sqrt price bounds (no-limit defaults)
    uint160 internal constant MIN_SQRT_RATIO = 4295128740;
    uint160 internal constant MAX_SQRT_RATIO = 1461446703485210103287273052203988822378723970341;

    function decode(bytes memory data) internal pure returns (UniswapV3Step memory step) {
        (step.pool, step.tokenIn, step.tokenOut) = abi.decode(data, (address, address, address));
    }

    function execute(uint256 amountIn, address recipient, bytes memory data) internal returns (uint256 amountOut) {
        if (amountIn == 0) revert InsufficientInputAmount();

        UniswapV3Step memory step = decode(data);
        IUniswapV3Pool pool = IUniswapV3Pool(step.pool);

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

        // Default price limit; canonical UniswapV3 bounds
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
