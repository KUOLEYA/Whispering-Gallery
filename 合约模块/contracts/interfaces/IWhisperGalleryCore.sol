// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./IWhisperGalleryTypes.sol";

interface IWhisperGalleryCore {
    function createWhisper(bytes32 encryptedHash, address nextPlayer) external payable;

    function submitRelay(uint256 whisperId, bytes32 encryptedHash, address nextPlayer) external;

    function handleTimeout(uint256 whisperId, address nextPlayer) external;

    function unveilWhisper(uint256 whisperId) external;

    function getWhisper(uint256 whisperId) external view returns (Whisper memory);

    function getRelayNodes(uint256 whisperId) external view returns (RelayNode[] memory);

    function getCurrentPlayer(uint256 whisperId) external view returns (address);

    function isCompleted(uint256 whisperId) external view returns (bool);

    function getStatus(uint256 whisperId) external view returns (WhisperStatus);

    function setVault(address vault) external;

    function setNFT(address nft) external;
}