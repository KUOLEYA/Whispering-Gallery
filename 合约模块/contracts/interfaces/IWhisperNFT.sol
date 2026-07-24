// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IWhisperNFT {
    function mintTreeNFT(uint256 whisperId, address[] calldata players) external;

    function tokenURI(uint256 tokenId) external view returns (string memory);

    function setCoreContract(address core) external;

    function isMinted(uint256 whisperId, address player) external view returns (bool);

    function setUnveiled(uint256 whisperId) external;
}