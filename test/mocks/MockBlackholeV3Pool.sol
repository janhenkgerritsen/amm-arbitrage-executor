// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IAlgebraPool} from "../../src/interfaces/IAlgebraPool.sol";
import {IAlgebraSwapCallback} from "../../src/interfaces/IAlgebraSwapCallback.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract MockBlackholeV3Pool is IAlgebraPool {
    address public override token0;
    address public override token1;

    uint256 public nextAmountOut;

    int256 public lastAmountRequired;

    constructor(address _token0, address _token1) {
        token0 = _token0;
        token1 = _token1;
    }

    function setNextAmountOut(uint256 amountOut) external {
        nextAmountOut = amountOut;
    }

    function swap(
        address recipient,
        bool zeroToOne,
        int256 amountRequired,
        uint160, // limitSqrtPrice
        bytes calldata data
    )
        external
        override
        returns (int256 amount0, int256 amount1)
    {
        // Simple exact-input model:
        // executor pays `amountSpecified` of tokenIn, receives `nextAmountOut` of tokenOut

        if (zeroToOne) {
            // token0 in, token1 out
            amount0 = amountRequired; // positive: executor pays token0
            amount1 = -int256(nextAmountOut); // negative: executor receives token1
        } else {
            // token1 in, token0 out
            amount0 = -int256(nextAmountOut);
            amount1 = amountRequired;
        }

        // callback to executor so it transfers tokenIn to this pool
        IAlgebraSwapCallback(msg.sender).algebraSwapCallback(amount0, amount1, data);

        // send tokenOut to recipient
        if (zeroToOne && nextAmountOut > 0) {
            IERC20(token1).transfer(recipient, nextAmountOut);
        } else if (!zeroToOne && nextAmountOut > 0) {
            IERC20(token0).transfer(recipient, nextAmountOut);
        }
    }
}
