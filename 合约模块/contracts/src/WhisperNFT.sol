// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import "@openzeppelin/contracts/token/common/ERC2981.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/security/Pausable.sol";
import "../interfaces/IWhisperNFT.sol";
import "../errors/WhisperGalleryErrors.sol";

contract WhisperNFT is IWhisperNFT, ERC721, ERC721URIStorage, ERC2981, Ownable, AccessControl, Pausable {
    bytes32 public constant CORE_ROLE = keccak256("CORE_ROLE");
    
    uint256 private _nextTokenId;
    address private _coreContract;
    
    mapping(uint256 => mapping(address => bool)) private _minted;
    mapping(uint256 => uint256) private _whisperTokenId;
    mapping(uint256 => bool) private _unveiled;
    
    string private _baseURIValue;
    string private _unrevealedURI;
    
    uint96 public constant ROYALTY_FEE = 500;

    event NFTMinted(uint256 indexed tokenId, address indexed player, uint256 indexed whisperId);

    modifier onlyCore() {
        if (msg.sender != _coreContract) {
            revert NotCoreContract();
        }
        _;
    }

    /**
     * @notice Constructor
     * @param name_ The name of the token
     * @param symbol_ The symbol of the token
     * @param baseURI_ The base URI for token metadata
     * @param unrevealedURI_ The URI for unrevealed tokens
     */
    constructor(
        string memory name_,
        string memory symbol_,
        string memory baseURI_,
        string memory unrevealedURI_
    ) ERC721(name_, symbol_) {
        _baseURIValue = baseURI_;
        _unrevealedURI = unrevealedURI_;
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _setDefaultRoyalty(msg.sender, ROYALTY_FEE);
    }

    /**
     * @notice Mints NFTs for participants of a whisper (only callable by core)
     * @param whisperId The ID of the whisper
     * @param players Array of participant addresses to mint NFTs for
     */
    function mintTreeNFT(uint256 whisperId, address[] calldata players) external override onlyCore whenNotPaused {
        uint256 length = players.length;
        for (uint256 i = 0; i < length; ) {
            address player = players[i];
            if (_minted[whisperId][player]) {
                revert AlreadyMinted();
            }
            
            uint256 tokenId = _nextTokenId++;
            _mint(player, tokenId);
            
            _minted[whisperId][player] = true;
            _whisperTokenId[tokenId] = whisperId;
            
            emit NFTMinted(tokenId, player, whisperId);
            
            unchecked {
                i++;
            }
        }
    }

    /**
     * @notice Returns the token URI for a given token ID
     * @param tokenId The ID of the token
     * @return The token URI
     */
    function tokenURI(uint256 tokenId) public view override(IWhisperNFT, ERC721, ERC721URIStorage) returns (string memory) {
        if (!_exists(tokenId)) {
            revert InvalidTokenId();
        }
        
        uint256 whisperId = _whisperTokenId[tokenId];
        if (!_unveiled[whisperId]) {
            return _unrevealedURI;
        }
        
        return string(abi.encodePacked(_baseURIValue, _toString(tokenId), ".json"));
    }

    /**
     * @notice Sets a whisper as unveiled (only callable by core)
     * @param whisperId The ID of the whisper
     */
    function setUnveiled(uint256 whisperId) external onlyCore {
        _unveiled[whisperId] = true;
    }

    /**
     * @notice Checks if an NFT has been minted for a player in a whisper
     * @param whisperId The ID of the whisper
     * @param player The address of the player
     * @return True if minted, false otherwise
     */
    function isMinted(uint256 whisperId, address player) external view override returns (bool) {
        return _minted[whisperId][player];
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
     * @notice Sets the royalty receiver address
     * @param receiver The address to receive royalties
     */
    function setRoyaltyReceiver(address receiver) external onlyOwner {
        if (receiver == address(0)) {
            revert ZeroAddress();
        }
        _setDefaultRoyalty(receiver, ROYALTY_FEE);
    }

    /**
     * @notice Sets the base URI for token metadata
     * @param baseURI_ The new base URI
     */
    function setBaseURI(string calldata baseURI_) external onlyOwner {
        _baseURIValue = baseURI_;
    }

    /**
     * @notice Sets the unrevealed URI for tokens
     * @param unrevealedURI_ The new unrevealed URI
     */
    function setUnrevealedURI(string calldata unrevealedURI_) external onlyOwner {
        _unrevealedURI = unrevealedURI_;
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
     * @notice Burns a token
     * @param tokenId The ID of the token to burn
     */
    function _burn(uint256 tokenId) internal override(ERC721, ERC721URIStorage) {
        super._burn(tokenId);
        _resetTokenRoyalty(tokenId);
    }

    /**
     * @notice Returns the royalty info for a token
     * @param tokenId The ID of the token
     * @param salePrice The sale price of the token
     * @return The royalty receiver and amount
     */
    function royaltyInfo(uint256 tokenId, uint256 salePrice) public view override returns (address, uint256) {
        return super.royaltyInfo(tokenId, salePrice);
    }

    /**
     * @notice Checks if the contract supports a given interface
     * @param interfaceId The interface ID
     * @return True if supported, false otherwise
     */
    function supportsInterface(bytes4 interfaceId) public view override(ERC721, ERC721URIStorage, ERC2981, AccessControl) returns (bool) {
        return super.supportsInterface(interfaceId);
    }

    /**
     * @notice Converts a uint256 to its string representation
     * @param value The uint256 value to convert
     * @return The string representation
     */
    function _toString(uint256 value) internal pure returns (string memory) {
        if (value == 0) {
            return "0";
        }
        uint256 temp = value;
        uint256 digits;
        while (temp != 0) {
            digits++;
            temp /= 10;
        }
        bytes memory buffer = new bytes(digits);
        while (value != 0) {
            digits -= 1;
            buffer[digits] = bytes1(uint8(48 + uint256(value % 10)));
            value /= 10;
        }
        return string(buffer);
    }
}