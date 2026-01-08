// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {IBlackholeV2Pair} from "../interfaces/IBlackholeV2Pair.sol";

library BlackholeV2Executor {
    using SafeERC20 for IERC20;

    error InvalidTokens();
    error InsufficientInputAmount();
    error InsufficientOutputAmount();

    /// @dev Packed data layout for a Blackhole V2 step:
    /// abi.encode(
    ///   pair, tokenIn, tokenOut
    /// )
    struct BlackHoleV2Step {
        address pair;
        address tokenIn;
        address tokenOut;
    }

    function decode(bytes memory data) internal pure returns (BlackHoleV2Step memory step) {
        (step.pair, step.tokenIn, step.tokenOut) = abi.decode(data, (address, address, address));
    }

    /// @dev Executes a Blackhole V2-style swap using the encoded step data.
    /// The executor contract is assumed to already hold `amountIn` of `tokenIn`.
    /// Returns the amount of `tokenOut` received.
    function execute(uint256 amountIn, address recipient, bytes memory data) internal returns (uint256 amountOut) {
        if (amountIn == 0) revert InsufficientInputAmount();

        BlackHoleV2Step memory step = decode(data);
        IBlackholeV2Pair pair = IBlackholeV2Pair(step.pair);

        bool zeroForOne;
        {
            address token0 = pair.token0();
            address token1 = pair.token1();
            if (step.tokenIn == token0 && step.tokenOut == token1) {
                zeroForOne = true;
            } else if (step.tokenIn == token1 && step.tokenOut == token0) {
                zeroForOne = false;
            } else {
                revert InvalidTokens();
            }
        }

        // Trust the pair's pricing logic (handles volatile/stable + fee)
        amountOut = pair.getAmountOut(amountIn, step.tokenIn);
        if (amountOut == 0) revert InsufficientOutputAmount();

        uint256 amount0Out = zeroForOne ? 0 : amountOut;
        uint256 amount1Out = zeroForOne ? amountOut : 0;

        // Transfer input token to the pair and execute swap
        IERC20(step.tokenIn).safeTransfer(step.pair, amountIn);
        pair.swap(amount0Out, amount1Out, recipient, new bytes(0));
    }
}
