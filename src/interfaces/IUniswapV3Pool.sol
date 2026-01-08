// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IUniswapV3Pool {
    function token0() external view returns (address);
    function token1() external view returns (address);

    /// @notice Swap function as in Uniswap V3 core
    /// @param recipient Recipient of the output tokens
    /// @param zeroForOne true = token0 -> token1, false = token1 -> token0
    /// @param amountSpecified Exact input (positive) or exact output (negative)
    /// @param sqrtPriceLimitX96 Price limit, see core docs
    /// @param data Callback data passed to uniswapV3SwapCallback
    function swap(
        address recipient,
        bool zeroForOne,
        int256 amountSpecified,
        uint160 sqrtPriceLimitX96,
        bytes calldata data
    ) external returns (int256 amount0, int256 amount1);
}
