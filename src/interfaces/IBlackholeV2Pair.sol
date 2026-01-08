// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IBlackholeV2Pair {
    function token0() external view returns (address);
    function token1() external view returns (address);

    /// @notice Blackhole V2 specific quote function
    /// @param amountIn The amount of tokenIn sent to the pair
    /// @param tokenIn The input token address
    /// @return amountOut The quoted output amount for tokenOut
    function getAmountOut(uint256 amountIn, address tokenIn) external view returns (uint256 amountOut);

    /// @notice Swap function, same interface shape as Uniswap V2
    /// @param amount0Out Amount of token0 to send to `to`
    /// @param amount1Out Amount of token1 to send to `to`
    /// @param to Recipient of the output tokens
    /// @param data Callback data (used for flash loans, ignored by our executor)
    function swap(uint256 amount0Out, uint256 amount1Out, address to, bytes calldata data) external;
}
