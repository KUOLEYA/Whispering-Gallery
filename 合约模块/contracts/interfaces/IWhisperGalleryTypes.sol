// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

enum WhisperStatus {
    Created,
    Relaying,
    Completed,
    Cancelled
}

struct Whisper {
    uint256 id;
    address creator;
    uint8 currentGeneration;
    address currentPlayer;
    bool unveiled;
    uint256 createdAt;
    uint256 deadline;
    bytes32 encryptedHash;
}

struct RelayNode {
    uint8 generation;
    address player;
    bytes32 encryptedHash;
    uint256 timestamp;
}