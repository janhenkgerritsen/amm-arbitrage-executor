// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IRamsesV2SwapCallback {
    /// @notice Called by a Ramses/Pharaoh CL pool after a swap to collect input tokens
    function ramsesV2SwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata data) external;
}
