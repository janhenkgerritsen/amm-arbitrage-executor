// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Callback for IAlgebraPool#swap
interface IAlgebraSwapCallback {
    /// @notice Called to `msg.sender` after executing a swap via IAlgebraPool#swap
    /// @dev In the implementation you MUST pay the pool the tokens owed
    /// @param amount0Delta The token0 delta of the pool: positive if the pool needs to receive token0
    /// @param amount1Delta The token1 delta of the pool: positive if the pool needs to receive token1
    /// @param data Arbitrary data passed from the caller via IAlgebraPool#swap
    function algebraSwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata data) external;
}
