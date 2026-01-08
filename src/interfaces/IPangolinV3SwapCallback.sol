// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IPangolinV3SwapCallback {
    /// @notice Called by Pangolin V3 pools after a swap to collect input tokens
    function pangolinv3SwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata data) external;
}
