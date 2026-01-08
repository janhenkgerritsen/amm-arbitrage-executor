// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import {Executor} from "../src/Executor.sol";

contract DeployExecutor is Script {
    function run() external {
        uint256 deployerKey = vm.envUint("DEPLOYER_PRIVATE_KEY");

        vm.startBroadcast(deployerKey);
        Executor executor = new Executor();
        vm.stopBroadcast();

        console2.log("Executor deployed at:", address(executor));
    }
}
