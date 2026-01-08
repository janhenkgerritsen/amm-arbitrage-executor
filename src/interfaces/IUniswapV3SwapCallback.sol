// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IUniswapV3SwapCallback {
    /// @notice Called by the pool after `swap`
    /// @dev One of amount0Delta / amount1Delta will be positive (what we must pay)
    function uniswapV3SwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata data) external;
}
