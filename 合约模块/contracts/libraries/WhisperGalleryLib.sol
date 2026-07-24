// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "../interfaces/IWhisperGalleryTypes.sol";

library WhisperGalleryLib {
    uint8 public constant MAX_GENERATION = 10;
    uint256 public constant DEFAULT_DEADLINE = 24 hours;

    /**
     * @notice Checks if a whisper is completed
     * @param whisper The Whisper struct
     * @return True if completed, false otherwise
     */
    function isCompleted(Whisper storage whisper) internal view returns (bool) {
        return whisper.currentGeneration >= MAX_GENERATION || whisper.unveiled;
    }

    /**
     * @notice Gets the status of a whisper
     * @param whisper The Whisper struct
     * @return The WhisperStatus enum value
     */
    function getStatus(Whisper storage whisper) internal view returns (WhisperStatus) {
        if (whisper.unveiled) {
            return WhisperStatus.Completed;
        }
        if (whisper.currentGeneration >= MAX_GENERATION) {
            return WhisperStatus.Completed;
        }
        if (block.timestamp > whisper.deadline) {
            return WhisperStatus.Cancelled;
        }
        if (whisper.currentGeneration == 0) {
            return WhisperStatus.Created;
        }
        return WhisperStatus.Relaying;
    }

    /**
     * @notice Checks if a generation is valid
     * @param generation The generation number
     * @return True if valid, false otherwise
     */
    function isValidGeneration(uint8 generation) internal pure returns (bool) {
        return generation <= MAX_GENERATION;
    }

    /**
     * @notice Checks if a generation is complete
     * @param generation The generation number
     * @return True if complete, false otherwise
     */
    function isGenerationComplete(uint8 generation) internal pure returns (bool) {
        return generation >= MAX_GENERATION;
    }

    /**
     * @notice Calculates a new deadline
     * @return The new deadline timestamp
     */
    function calculateNewDeadline() internal view returns (uint256) {
        return block.timestamp + DEFAULT_DEADLINE;
    }

    /**
     * @notice Checks if a caller can relay a whisper
     * @param whisper The Whisper struct
     * @param caller The address of the caller
     * @return True if can relay, false otherwise
     */
    function canRelay(Whisper storage whisper, address caller) internal view returns (bool) {
        return whisper.currentPlayer == caller && block.timestamp <= whisper.deadline;
    }

    /**
     * @notice Checks if a whisper can be unveiled
     * @param whisper The Whisper struct
     * @return True if can unveil, false otherwise
     */
    function canUnveil(Whisper storage whisper) internal view returns (bool) {
        return whisper.currentGeneration >= MAX_GENERATION && !whisper.unveiled;
    }

    /**
     * @notice Checks if a whisper is timed out
     * @param whisper The Whisper struct
     * @return True if timed out, false otherwise
     */
    function isTimedOut(Whisper storage whisper) internal view returns (bool) {
        return block.timestamp > whisper.deadline && !whisper.unveiled;
    }
}