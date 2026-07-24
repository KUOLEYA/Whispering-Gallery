// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IWhisperVault {
    function depositStake(address player) external payable;

    function slashStake(address player) external;

    function withdrawReward(address to) external;

    function balanceOf(address player) external view returns (uint256);

    function rewardPool() external view returns (uint256);

    function setCoreContract(address core) external;
}