// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IUniswapV3Pool} from "../../src/interfaces/IUniswapV3Pool.sol";
import {IUniswapV3SwapCallback} from "../../src/interfaces/IUniswapV3SwapCallback.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract MockUniswapV3Pool is IUniswapV3Pool {
    address public override token0;
    address public override token1;

    uint256 public nextAmountOut; // configured in tests

    constructor(address _token0, address _token1) {
        token0 = _token0;
        token1 = _token1;
    }

    function setNextAmountOut(uint256 amountOut) external {
        nextAmountOut = amountOut;
    }

    function swap(
        address recipient,
        bool zeroForOne,
        int256 amountSpecified,
        uint160, // sqrtPriceLimitX96
        bytes calldata data
    )
        external
        returns (int256 amount0, int256 amount1)
    {
        // Simple exact-input model:
        // executor pays `amountSpecified` of tokenIn, receives `nextAmountOut` of tokenOut

        if (zeroForOne) {
            // token0 in, token1 out
            amount0 = amountSpecified; // positive: executor pays token0
            amount1 = -int256(nextAmountOut); // negative: executor receives token1
        } else {
            // token1 in, token0 out
            amount0 = -int256(nextAmountOut);
            amount1 = amountSpecified;
        }

        // callback to executor so it transfers tokenIn to this pool
        IUniswapV3SwapCallback(msg.sender).uniswapV3SwapCallback(amount0, amount1, data);

        // send tokenOut to recipient
        if (zeroForOne && nextAmountOut > 0) {
            IERC20(token1).transfer(recipient, nextAmountOut);
        } else if (!zeroForOne && nextAmountOut > 0) {
            IERC20(token0).transfer(recipient, nextAmountOut);
        }
    }
}
