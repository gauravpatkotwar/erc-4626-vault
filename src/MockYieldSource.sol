// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/**
 * @title MockYieldSource
 * @dev Simulates a yield-generating strategy. The owner can credit yield to
 * the vault's underlying asset balance, which the vault harvests via harvest().
 */
contract MockYieldSource {
    address public vault;
    address public owner;
    uint256 public totalYieldDistributed;

    event YieldCredited(address indexed vault, uint256 assets);

    constructor(address _vault) {
        vault = _vault;
        owner = msg.sender;
    }

    /**
     * @dev Credit yield assets to the vault. The vault will call harvestYield()
     * to receive this amount.
     */
    function creditYield(uint256 assets) external {
        require(msg.sender == owner, "Not owner");
        totalYieldDistributed += assets;
        emit YieldCredited(vault, assets);
    }

    /**
     * @dev Called by the vault during harvest(). Returns the total yield assets
     * available to be harvested.
     */
    function harvestYield() external view returns (uint256) {
        return totalYieldDistributed;
    }
}