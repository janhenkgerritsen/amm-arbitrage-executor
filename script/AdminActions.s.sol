// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";

interface IExecutor {
    function withdrawToken(address token, address to, uint256 amount) external;
    function sweepToken(address token, address to) external;
}

enum Action {
    Withdraw,
    Sweep
}

contract AdminActions is Script {
    Action action = Action.Sweep;
    address token = 0xB31f66AA3C1e785363F0875A1B74E27b85FD66c7; // WAVAX
    uint256 amount = 1e16; // 0.01 WAVAX

    function run() external {
        uint256 deployerKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address contractAddress = vm.envAddress("EXECUTOR_ADDRESS");
        address to = vm.envAddress("DEPLOYER_ADDRESS");

        vm.startBroadcast(deployerKey);

        IExecutor exec = IExecutor(contractAddress);

        if (action == Action.Withdraw) {
            exec.withdrawToken(token, to, amount);
        } else if (action == Action.Sweep) {
            exec.sweepToken(token, to);
        } else {
            revert("Invalid action");
        }

        vm.stopBroadcast();
    }
}
