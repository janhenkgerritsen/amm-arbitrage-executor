// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IPharaohV3Pool {
    function token0() external view returns (address);
    function token1() external view returns (address);

    /// @notice Ramses/Pharaoh CL-style swap
    /// @param recipient Address receiving the output tokens
    /// @param zeroForOne True if swapping token0 for token1, false for token1->token0
    /// @param amountSpecified Exact input or output amount (here we use exact input > 0)
    /// @param sqrtPriceLimitX96 Price limit for the swap
    /// @param data Callback data forwarded to ramsesV2SwapCallback
    /// @return amount0 Delta of token0 balance of the pool
    /// @return amount1 Delta of token1 balance of the pool
    function swap(
        address recipient,
        bool zeroForOne,
        int256 amountSpecified,
        uint160 sqrtPriceLimitX96,
        bytes calldata data
    ) external returns (int256 amount0, int256 amount1);
}
