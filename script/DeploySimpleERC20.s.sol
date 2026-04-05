// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/SimpleERC20.sol";

contract DeploySimpleERC20Script is Script {
    function run() external returns (SimpleERC20 token) {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");

        vm.startBroadcast(deployerKey);
        token = new SimpleERC20("Test Token", "TEST", 1_000_000 * 1e18);
        vm.stopBroadcast();
    }
}
