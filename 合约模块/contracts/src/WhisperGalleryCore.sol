// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/security/Pausable.sol";
import "../interfaces/IWhisperGalleryCore.sol";
import "../interfaces/IWhisperGalleryTypes.sol";
import "../interfaces/IWhisperVault.sol";
import "../interfaces/IWhisperNFT.sol";
import "../errors/WhisperGalleryErrors.sol";
import "../libraries/WhisperGalleryLib.sol";

contract WhisperGalleryCore is IWhisperGalleryCore, Ownable, ReentrancyGuard, Pausable {
    using WhisperGalleryLib for Whisper;

    uint256 private _nextWhisperId;
    
    mapping(uint256 => Whisper) private _whispers;
    mapping(uint256 => RelayNode[]) private _relayNodes;
    mapping(uint256 => address[]) private _participants;
    mapping(uint256 => mapping(address => bool)) private _participantSet;
    
    IWhisperVault private _vault;
    IWhisperNFT private _nft;
    
    uint256 public stakeAmount;

    event WhisperCreated(uint256 indexed whisperId, address indexed creator, address indexed nextPlayer);
    event WhisperRelayed(uint256 indexed whisperId, uint8 generation, address indexed player);
    event WhisperTimeout(uint256 indexed whisperId, address indexed player);
    event WhisperUnveiled(uint256 indexed whisperId);

    modifier onlyCurrentPlayer(uint256 whisperId) {
        Whisper storage whisper = _whispers[whisperId];
        if (whisper.currentPlayer != msg.sender) {
            revert NotCurrentPlayer();
        }
        _;
    }

    modifier onlyValidWhisper(uint256 whisperId) {
        Whisper storage whisper = _whispers[whisperId];
        if (whisper.creator == address(0)) {
            revert InvalidWhisperId();
        }
        _;
    }

    /**
     * @notice Constructor
     * @param stakeAmount_ The amount of stake required to create a whisper
     */
    constructor(uint256 stakeAmount_) {
        stakeAmount = stakeAmount_;
    }

    /**
     * @notice Creates a new whisper
     * @param encryptedHash The encrypted content hash
     * @param nextPlayer The address of the next player to relay the whisper
     */
    function createWhisper(bytes32 encryptedHash, address nextPlayer) external payable whenNotPaused {
        if (nextPlayer == address(0)) {
            revert ZeroAddress();
        }
        if (msg.value < stakeAmount) {
            revert InsufficientStake();
        }

        uint256 whisperId = _nextWhisperId++;
        
        _whispers[whisperId] = Whisper({
            id: whisperId,
            creator: msg.sender,
            currentGeneration: 0,
            currentPlayer: nextPlayer,
            unveiled: false,
            createdAt: block.timestamp,
            deadline: block.timestamp + WhisperGalleryLib.DEFAULT_DEADLINE,
            encryptedHash: encryptedHash
        });

        _relayNodes[whisperId].push(RelayNode({
            generation: 0,
            player: msg.sender,
            encryptedHash: encryptedHash,
            timestamp: block.timestamp
        }));

        _addParticipant(whisperId, msg.sender);

        _vault.depositStake{value: msg.value}(nextPlayer);

        emit WhisperCreated(whisperId, msg.sender, nextPlayer);
    }

    /**
     * @notice Submits a relay for a whisper
     * @param whisperId The ID of the whisper
     * @param encryptedHash The new encrypted content hash
     * @param nextPlayer The address of the next player
     */
    function submitRelay(uint256 whisperId, bytes32 encryptedHash, address nextPlayer) external nonReentrant whenNotPaused onlyValidWhisper(whisperId) onlyCurrentPlayer(whisperId) {
        Whisper storage whisper = _whispers[whisperId];
        
        if (whisper.unveiled) {
            revert AlreadyCompleted();
        }
        if (block.timestamp > whisper.deadline) {
            revert Timeout();
        }
        if (whisper.currentGeneration >= WhisperGalleryLib.MAX_GENERATION) {
            revert GenerationLimitReached();
        }

        uint8 newGeneration = whisper.currentGeneration + 1;
        
        _relayNodes[whisperId].push(RelayNode({
            generation: newGeneration,
            player: msg.sender,
            encryptedHash: encryptedHash,
            timestamp: block.timestamp
        }));

        _addParticipant(whisperId, msg.sender);

        whisper.currentGeneration = newGeneration;
        whisper.encryptedHash = encryptedHash;
        whisper.deadline = block.timestamp + WhisperGalleryLib.DEFAULT_DEADLINE;

        if (newGeneration >= WhisperGalleryLib.MAX_GENERATION) {
            whisper.unveiled = true;
            whisper.currentPlayer = address(0);
            
            _mintNFTs(whisperId);
            
            emit WhisperUnveiled(whisperId);
        } else {
            if (nextPlayer == address(0)) {
                revert ZeroAddress();
            }
            whisper.currentPlayer = nextPlayer;
            
            emit WhisperRelayed(whisperId, newGeneration, msg.sender);
        }
    }

    /**
     * @notice Handles timeout for a whisper
     * @param whisperId The ID of the whisper
     * @param nextPlayer The address of the next player to continue the relay
     */
    function handleTimeout(uint256 whisperId, address nextPlayer) external nonReentrant whenNotPaused onlyValidWhisper(whisperId) {
        Whisper storage whisper = _whispers[whisperId];
        
        if (whisper.unveiled) {
            revert AlreadyCompleted();
        }
        if (block.timestamp <= whisper.deadline) {
            revert DeadlineNotPassed();
        }

        address timedOutPlayer = whisper.currentPlayer;
        
        _vault.slashStake(timedOutPlayer);

        if (whisper.currentGeneration >= WhisperGalleryLib.MAX_GENERATION - 1) {
            whisper.unveiled = true;
            whisper.currentPlayer = address(0);
            
            _mintNFTs(whisperId);
            
            emit WhisperUnveiled(whisperId);
        } else {
            uint8 newGeneration = whisper.currentGeneration + 1;
            
            _relayNodes[whisperId].push(RelayNode({
                generation: newGeneration,
                player: timedOutPlayer,
                encryptedHash: whisper.encryptedHash,
                timestamp: block.timestamp
            }));

            _addParticipant(whisperId, timedOutPlayer);

            whisper.currentGeneration = newGeneration;
            whisper.currentPlayer = nextPlayer;
            whisper.deadline = block.timestamp + WhisperGalleryLib.DEFAULT_DEADLINE;
        }

        emit WhisperTimeout(whisperId, timedOutPlayer);
    }

    /**
     * @notice Unveils a whisper that has reached max generation
     * @param whisperId The ID of the whisper
     */
    function unveilWhisper(uint256 whisperId) external nonReentrant whenNotPaused onlyValidWhisper(whisperId) {
        Whisper storage whisper = _whispers[whisperId];
        
        if (!whisper.canUnveil()) {
            revert NotCompleted();
        }
        if (whisper.unveiled) {
            revert AlreadyCompleted();
        }

        whisper.unveiled = true;
        whisper.currentPlayer = address(0);
        
        _mintNFTs(whisperId);
        
        emit WhisperUnveiled(whisperId);
    }

    /**
     * @notice Gets the whisper data
     * @param whisperId The ID of the whisper
     * @return The Whisper struct
     */
    function getWhisper(uint256 whisperId) external view override returns (Whisper memory) {
        return _whispers[whisperId];
    }

    /**
     * @notice Gets the relay nodes for a whisper
     * @param whisperId The ID of the whisper
     * @return Array of RelayNode structs
     */
    function getRelayNodes(uint256 whisperId) external view override returns (RelayNode[] memory) {
        return _relayNodes[whisperId];
    }

    /**
     * @notice Gets the current player for a whisper
     * @param whisperId The ID of the whisper
     * @return Address of the current player
     */
    function getCurrentPlayer(uint256 whisperId) external view override returns (address) {
        return _whispers[whisperId].currentPlayer;
    }

    /**
     * @notice Checks if a whisper is completed
     * @param whisperId The ID of the whisper
     * @return True if completed, false otherwise
     */
    function isCompleted(uint256 whisperId) external view override returns (bool) {
        return _whispers[whisperId].isCompleted();
    }

    /**
     * @notice Gets the status of a whisper
     * @param whisperId The ID of the whisper
     * @return The WhisperStatus enum value
     */
    function getStatus(uint256 whisperId) external view override returns (WhisperStatus) {
        return _whispers[whisperId].getStatus();
    }

    /**
     * @notice Gets the participants for a whisper
     * @param whisperId The ID of the whisper
     * @return Array of participant addresses
     */
    function getParticipants(uint256 whisperId) external view returns (address[] memory) {
        return _participants[whisperId];
    }

    /**
     * @notice Sets the vault contract address
     * @param vault The address of the vault contract
     */
    function setVault(address vault) external override onlyOwner {
        if (vault == address(0)) {
            revert ZeroAddress();
        }
        _vault = IWhisperVault(vault);
    }

    /**
     * @notice Sets the NFT contract address
     * @param nft The address of the NFT contract
     */
    function setNFT(address nft) external override onlyOwner {
        if (nft == address(0)) {
            revert ZeroAddress();
        }
        _nft = IWhisperNFT(nft);
    }

    /**
     * @notice Sets the stake amount
     * @param stakeAmount_ The new stake amount
     */
    function setStakeAmount(uint256 stakeAmount_) external onlyOwner {
        stakeAmount = stakeAmount_;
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

    /**
     * @notice Mints NFTs for all participants of a whisper
     * @param whisperId The ID of the whisper
     */
    function _mintNFTs(uint256 whisperId) internal {
        address[] memory participants = _participants[whisperId];
        _nft.mintTreeNFT(whisperId, participants);
        _nft.setUnveiled(whisperId);
    }

    /**
     * @notice Adds a participant to a whisper if not already added
     * @param whisperId The ID of the whisper
     * @param participant The address of the participant
     */
    function _addParticipant(uint256 whisperId, address participant) internal {
        if (!_participantSet[whisperId][participant]) {
            _participantSet[whisperId][participant] = true;
            _participants[whisperId].push(participant);
        }
    }
}