// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../src/ERC4626Vault.sol";
import "../src/MockERC20.sol";
import "../src/MockYieldSource.sol";

contract DeployScript is Script {
    function run() external {
        vm.startBroadcast();

        // Deploy underlying asset (USDC-like, 6 decimals)
        MockERC20 usdc = new MockERC20("USD Coin", "USDC", 10_000_000 * 10**6);

        // Deploy yield source (mock strategy)
        MockYieldSource yieldSource = new MockYieldSource(address(this));

        // Deploy vault
        ERC4626Vault vault = new ERC4626Vault(
            "USDC Yield Vault",
            "vUSDC",
            address(usdc),
            address(yieldSource)
        );

        console.log("USDC:", address(usdc));
        console.log("YieldSource:", address(yieldSource));
        console.log("Vault:", address(vault));

        vm.stopBroadcast();
    }
}