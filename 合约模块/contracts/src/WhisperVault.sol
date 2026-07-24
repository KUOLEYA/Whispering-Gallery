// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/security/Pausable.sol";
import "../interfaces/IWhisperVault.sol";
import "../errors/WhisperGalleryErrors.sol";

contract WhisperVault is IWhisperVault, Ownable, AccessControl, ReentrancyGuard, Pausable {
    bytes32 public constant CORE_ROLE = keccak256("CORE_ROLE");
    
    mapping(address => uint256) private _stakes;
    uint256 private _rewardPool;
    address private _coreContract;

    event StakeDeposited(address indexed player, uint256 amount);
    event StakeSlashed(address indexed player, uint256 amount);
    event RewardWithdrawn(address indexed player, uint256 amount);

    modifier onlyCore() {
        if (msg.sender != _coreContract) {
            revert NotCoreContract();
        }
        _;
    }

    /**
     * @notice Constructor
     */
    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
    }

    /**
     * @notice Deposits stake for a player
     * @param player The address of the player
     */
    function depositStake(address player) external payable override whenNotPaused {
        if (player == address(0)) {
            revert ZeroAddress();
        }
        if (msg.value == 0) {
            revert InsufficientStake();
        }
        
        _stakes[player] += msg.value;
        
        emit StakeDeposited(player, msg.value);
    }

    /**
     * @notice Slashes stake from a player (only callable by core)
     * @param player The address of the player
     */
    function slashStake(address player) external override onlyCore whenNotPaused {
        if (player == address(0)) {
            revert ZeroAddress();
        }
        
        uint256 stake = _stakes[player];
        if (stake == 0) {
            revert InsufficientStake();
        }
        
        _stakes[player] = 0;
        _rewardPool += stake;
        
        emit StakeSlashed(player, stake);
    }

    /**
     * @notice Withdraws reward to specified address (only callable by core)
     * @param to The address to withdraw rewards to
     */
    function withdrawReward(address to) external override onlyCore nonReentrant whenNotPaused {
        if (to == address(0)) {
            revert ZeroAddress();
        }
        if (_rewardPool == 0) {
            revert NoRewardToWithdraw();
        }
        
        uint256 reward = _rewardPool;
        _rewardPool = 0;
        
        (bool success, ) = to.call{value: reward}("");
        if (!success) {
            revert WithdrawalFailed();
        }
        
        emit RewardWithdrawn(to, reward);
    }

    /**
     * @notice Gets the stake balance of a player
     * @param player The address of the player
     * @return The stake balance
     */
    function balanceOf(address player) external view override returns (uint256) {
        return _stakes[player];
    }

    /**
     * @notice Gets the reward pool balance
     * @return The reward pool balance
     */
    function rewardPool() external view override returns (uint256) {
        return _rewardPool;
    }

    /**
     * @notice Sets the core contract address
     * @param core The address of the core contract
     */
    function setCoreContract(address core) external override onlyOwner {
        if (core == address(0)) {
            revert ZeroAddress();
        }
        _coreContract = core;
        _grantRole(CORE_ROLE, core);
    }

    /**
     * @notice Pauses the contract
     */
    function pause() external onlyOwner {
        _pause();
    }

    /**
     * @notice Unpauses the contract
     */
    function unpause() external onlyOwner {
        _unpause();
    }

    receive() external payable {}

    fallback() external payable {}
}