// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @dev Minimal ownable pattern for the Executor.
///      Very similar to OpenZeppelin's Ownable, but local to avoid version issues.
abstract contract ExecutorOwnable {
    address private _owner;

    error NotOwner();
    error InvalidOwner();

    constructor() {
        _owner = msg.sender;
    }

    modifier onlyOwner() {
        if (msg.sender != _owner) revert NotOwner();
        _;
    }

    function owner() public view returns (address) {
        return _owner;
    }

    function transferOwnership(address newOwner) public onlyOwner {
        if (newOwner == address(0)) revert InvalidOwner();
        _owner = newOwner;
    }
}
