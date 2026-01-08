// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {IAlgebraPool} from "../interfaces/IAlgebraPool.sol";

library BlackholeV3Executor {
    using SafeERC20 for IERC20;

    error InvalidTokens();
    error InsufficientInputAmount();

    /// @dev Packed data layout for a Blackhole V3 step:
    /// abi.encode(
    ///   pool, tokenIn, tokenOut
    /// )
    struct BlackholeV3Step {
        address pool;
        address tokenIn;
        address tokenOut;
    }

    /// @dev Data passed to the Algebra swap callback
    struct CallbackData {
        address tokenIn;
    }

    // Algebra / Uniswap-style sqrt price bounds (no-limit defaults)
    uint160 internal constant MIN_SQRT_RATIO = 4295128740;
    uint160 internal constant MAX_SQRT_RATIO = 1461446703485210103287273052203988822378723970341;

    function decode(bytes memory data) internal pure returns (BlackholeV3Step memory step) {
        (step.pool, step.tokenIn, step.tokenOut) = abi.decode(data, (address, address, address));
    }

    /// @dev Executes a Blackhole V3 (Algebra) style swap using the encoded step data.
    /// The caller (executor contract) is assumed to already hold `amountIn` of `tokenIn`.
    /// The `recipient` will receive the output tokens directly from the pool.
    /// Returns the amount of `tokenOut` received.
    function execute(uint256 amountIn, address recipient, bytes memory data) internal returns (uint256 amountOut) {
        if (amountIn == 0) revert InsufficientInputAmount();

        BlackholeV3Step memory step = decode(data);
        IAlgebraPool pool = IAlgebraPool(step.pool);

        bool zeroToOne;
        {
            address token0 = pool.token0();
            address token1 = pool.token1();

            if (step.tokenIn == token0 && step.tokenOut == token1) {
                zeroToOne = true;
            } else if (step.tokenIn == token1 && step.tokenOut == token0) {
                zeroToOne = false;
            } else {
                revert InvalidTokens();
            }
        }

        uint160 sqrtPriceLimit = zeroToOne ? MIN_SQRT_RATIO : MAX_SQRT_RATIO;
        bytes memory callbackData = abi.encode(CallbackData({tokenIn: step.tokenIn}));

        (int256 amount0Delta, int256 amount1Delta) =
            pool.swap(recipient, zeroToOne, int256(amountIn), sqrtPriceLimit, callbackData);

        // For exact input:
        // - zeroForOne: amount0Delta > 0 (paid in), amount1Delta < 0 (received)
        // - oneForZero: amount1Delta > 0 (paid in), amount0Delta < 0 (received)
        if (zeroToOne) {
            amountOut = uint256(-amount1Delta);
        } else {
            amountOut = uint256(-amount0Delta);
        }
    }
}
