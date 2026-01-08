// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IBlackholeV2Pair} from "../../src/interfaces/IBlackholeV2Pair.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract MockBlackholeV2Pair is IBlackholeV2Pair {
    address public override token0;
    address public override token1;

    uint112 private _reserve0;
    uint112 private _reserve1;

    uint256 public nextAmountOut;

    constructor(address _token0, address _token1) {
        token0 = _token0;
        token1 = _token1;
    }

    function setReserves(uint112 reserve0, uint112 reserve1) external {
        _reserve0 = reserve0;
        _reserve1 = reserve1;
    }

    function setNextAmountOut(uint256 amountOut) external {
        nextAmountOut = amountOut;
    }

    function getAmountOut(uint256, address) external view override returns (uint256 amountOut) {
        // For testing we ignore the actual pricing logic and just return a pre-set amount.
        return nextAmountOut;
    }

    function swap(uint256 amount0Out, uint256 amount1Out, address to, bytes calldata) external override {
        if (amount0Out > 0) {
            IERC20(token0).transfer(to, amount0Out);
            _reserve0 -= uint112(amount0Out);
        }

        if (amount1Out > 0) {
            IERC20(token1).transfer(to, amount1Out);
            _reserve1 -= uint112(amount1Out);
        }
    }
}
