// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../contracts/src/WhisperGalleryCore.sol";
import "../contracts/src/WhisperVault.sol";
import "../contracts/src/WhisperNFT.sol";
import "../contracts/interfaces/IWhisperGalleryTypes.sol";

contract WhisperGalleryTest is Test {
    WhisperGalleryCore core;
    WhisperVault vault;
    WhisperNFT nft;

    address alice = address(0x1);
    address bob = address(0x2);
    address charlie = address(0x3);
    address dave = address(0x4);
    address eve = address(0x5);
    address frank = address(0x6);
    address grace = address(0x7);
    address heidi = address(0x8);
    address ivan = address(0x9);
    address judy = address(0xA);
    address mallory = address(0xB);

    bytes32 constant TEST_HASH = keccak256("test whisper");
    uint256 constant STAKE_AMOUNT = 0.1 ether;

    function setUp() public {
        vault = new WhisperVault();
        nft = new WhisperNFT("Whispering Gallery", "WHISPER", "https://api.whispergallery.com/nft/", "https://api.whispergallery.com/nft/unrevealed.json");
        core = new WhisperGalleryCore(STAKE_AMOUNT);

        core.setVault(address(vault));
        core.setNFT(address(nft));
        vault.setCoreContract(address(core));
        nft.setCoreContract(address(core));

        vm.deal(alice, 10 ether);
        vm.deal(bob, 10 ether);
        vm.deal(charlie, 10 ether);
        vm.deal(dave, 10 ether);
        vm.deal(eve, 10 ether);
        vm.deal(frank, 10 ether);
        vm.deal(grace, 10 ether);
        vm.deal(heidi, 10 ether);
        vm.deal(ivan, 10 ether);
        vm.deal(judy, 10 ether);
        vm.deal(mallory, 10 ether);
    }

    function testCreateWhisper() public {
        vm.prank(alice);
        vm.expectEmit(true, true, true, true);
        emit WhisperGalleryCore.WhisperCreated(0, alice, bob);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        Whisper memory whisper = core.getWhisper(0);
        assertEq(whisper.id, 0);
        assertEq(whisper.creator, alice);
        assertEq(whisper.currentGeneration, 0);
        assertEq(whisper.currentPlayer, bob);
        assertFalse(whisper.unveiled);
        assertEq(whisper.encryptedHash, TEST_HASH);
    }

    function testCreateWhisperInsufficientStake() public {
        vm.prank(alice);
        vm.expectRevert("InsufficientStake()");
        core.createWhisper{value: STAKE_AMOUNT - 1}(TEST_HASH, bob);
    }

    function testCreateWhisperZeroAddress() public {
        vm.prank(alice);
        vm.expectRevert("ZeroAddress()");
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, address(0));
    }

    function testSubmitRelay() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        bytes32 newHash = keccak256("relay 1");
        vm.prank(bob);
        vm.expectEmit(true, true, true, true);
        emit WhisperGalleryCore.WhisperRelayed(0, 1, bob);
        core.submitRelay(0, newHash, charlie);

        Whisper memory whisper = core.getWhisper(0);
        assertEq(whisper.currentGeneration, 1);
        assertEq(whisper.currentPlayer, charlie);
        assertEq(whisper.encryptedHash, newHash);
    }

    function testSubmitRelayNotCurrentPlayer() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        vm.prank(charlie);
        vm.expectRevert("NotCurrentPlayer()");
        core.submitRelay(0, keccak256("bad"), dave);
    }

    function testSubmitRelayTimeout() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        vm.warp(block.timestamp + 25 hours);

        vm.prank(bob);
        vm.expectRevert("Timeout()");
        core.submitRelay(0, keccak256("late"), charlie);
    }

    function testSubmitRelayAlreadyCompleted() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        _completeRelayChain(0);

        vm.prank(bob);
        vm.expectRevert("AlreadyCompleted()");
        core.submitRelay(0, keccak256("too late"), charlie);
    }

    function testHandleTimeout() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        vm.warp(block.timestamp + 25 hours);

        vm.prank(charlie);
        vm.expectEmit(true, true, true, true);
        emit WhisperGalleryCore.WhisperTimeout(0, bob);
        core.handleTimeout(0);

        Whisper memory whisper = core.getWhisper(0);
        assertEq(whisper.currentGeneration, 1);
        assertEq(vault.rewardPool(), STAKE_AMOUNT);
    }

    function testHandleTimeoutNotExpired() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        vm.prank(charlie);
        vm.expectRevert("DeadlineNotPassed()");
        core.handleTimeout(0);
    }

    function testHandleTimeoutAlreadyCompleted() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        _completeRelayChain(0);

        vm.warp(block.timestamp + 25 hours);

        vm.prank(charlie);
        vm.expectRevert("AlreadyCompleted()");
        core.handleTimeout(0);
    }

    function testComplete10Generations() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        _completeRelayChain(0);

        Whisper memory whisper = core.getWhisper(0);
        assertTrue(whisper.unveiled);
        assertEq(whisper.currentGeneration, 10);
        assertEq(whisper.currentPlayer, address(0));
    }

    function testNFTMinting() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        _completeRelayChain(0);

        address[] memory participants = core.getParticipants(0);
        assertEq(participants.length, 11);

        for (uint256 i = 0; i < participants.length; i++) {
            assertTrue(nft.isMinted(0, participants[i]));
        }
    }

    function testRoyaltyInfo() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        _completeRelayChain(0);

        (address receiver, uint256 royalty) = nft.royaltyInfo(0, 100 ether);
        assertEq(royalty, 5 ether);
        assertEq(receiver, address(this));
    }

    function testStakeSlash() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        vm.warp(block.timestamp + 25 hours);

        vm.prank(charlie);
        core.handleTimeout(0);

        assertEq(vault.balanceOf(bob), 0);
        assertEq(vault.rewardPool(), STAKE_AMOUNT);
    }

    function testWithdrawReward() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        vm.warp(block.timestamp + 25 hours);

        vm.prank(charlie);
        core.handleTimeout(0);

        uint256 initialBalance = address(alice).balance;
        
        vm.prank(address(core));
        vault.withdrawReward(alice);

        assertEq(address(alice).balance, initialBalance + STAKE_AMOUNT);
        assertEq(vault.rewardPool(), 0);
    }

    function testWithdrawRewardNoReward() public {
        vm.prank(address(core));
        vm.expectRevert("NoRewardToWithdraw()");
        vault.withdrawReward(alice);
    }

    function testUnveilWhisper() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        for (uint256 i = 0; i < 9; i++) {
            _relayOnce(0, i);
        }

        Whisper memory whisper = core.getWhisper(0);
        assertEq(whisper.currentGeneration, 9);
        assertFalse(whisper.unveiled);

        vm.prank(alice);
        vm.expectEmit(true, true, true, true);
        emit WhisperGalleryCore.WhisperUnveiled(0);
        core.unveilWhisper(0);

        whisper = core.getWhisper(0);
        assertTrue(whisper.unveiled);
    }

    function testUnveilWhisperNotCompleted() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        vm.prank(alice);
        vm.expectRevert("NotCompleted()");
        core.unveilWhisper(0);
    }

    function testUnveilWhisperAlreadyUnveiled() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        _completeRelayChain(0);

        vm.prank(alice);
        vm.expectRevert("AlreadyCompleted()");
        core.unveilWhisper(0);
    }

    function testGetStatus() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        WhisperStatus status = core.getStatus(0);
        assertEq(uint256(status), uint256(WhisperStatus.Created));

        vm.prank(bob);
        core.submitRelay(0, keccak256("r1"), charlie);

        status = core.getStatus(0);
        assertEq(uint256(status), uint256(WhisperStatus.Relaying));

        _completeRelayChain(0);

        status = core.getStatus(0);
        assertEq(uint256(status), uint256(WhisperStatus.Completed));
    }

    function testIsCompleted() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        assertFalse(core.isCompleted(0));

        _completeRelayChain(0);

        assertTrue(core.isCompleted(0));
    }

    function testGetRelayNodes() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        RelayNode[] memory nodes = core.getRelayNodes(0);
        assertEq(nodes.length, 1);
        assertEq(nodes[0].generation, 0);
        assertEq(nodes[0].player, alice);

        vm.prank(bob);
        core.submitRelay(0, keccak256("r1"), charlie);

        nodes = core.getRelayNodes(0);
        assertEq(nodes.length, 2);
        assertEq(nodes[1].generation, 1);
        assertEq(nodes[1].player, bob);
    }

    function testGetCurrentPlayer() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        assertEq(core.getCurrentPlayer(0), bob);

        vm.prank(bob);
        core.submitRelay(0, keccak256("r1"), charlie);

        assertEq(core.getCurrentPlayer(0), charlie);
    }

    function testPauseAndUnpause() public {
        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        vm.prank(address(this));
        core.pause();

        vm.prank(bob);
        vm.expectRevert("ContractPaused()");
        core.submitRelay(0, keccak256("r1"), charlie);

        vm.prank(address(this));
        core.unpause();

        vm.prank(bob);
        core.submitRelay(0, keccak256("r1"), charlie);
    }

    function testFuzzCreateWhisper(bytes32 hash, address nextPlayer) public {
        vm.assume(nextPlayer != address(0));
        vm.assume(nextPlayer != address(vault));
        vm.assume(nextPlayer != address(nft));
        vm.assume(nextPlayer != address(core));

        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(hash, nextPlayer);

        Whisper memory whisper = core.getWhisper(0);
        assertEq(whisper.encryptedHash, hash);
        assertEq(whisper.currentPlayer, nextPlayer);
    }

    function testFuzzRelayGeneration(uint8 generation) public {
        vm.assume(generation < 10);

        vm.prank(alice);
        core.createWhisper{value: STAKE_AMOUNT}(TEST_HASH, bob);

        for (uint8 i = 0; i <= generation; i++) {
            _relayOnce(0, i);
        }

        Whisper memory whisper = core.getWhisper(0);
        assertEq(whisper.currentGeneration, generation + 1);
    }

    function _completeRelayChain(uint256 whisperId) internal {
        address[] memory players = [bob, charlie, dave, eve, frank, grace, heidi, ivan, judy, mallory];
        
        for (uint256 i = 0; i < 10; i++) {
            bytes32 hash = keccak256(abi.encodePacked("relay", i));
            address nextPlayer = (i < 9) ? players[i + 1] : address(0);
            
            vm.prank(players[i]);
            if (i < 9) {
                core.submitRelay(whisperId, hash, nextPlayer);
            } else {
                core.submitRelay(whisperId, hash, mallory);
            }
        }
    }

    function _relayOnce(uint256 whisperId, uint256 index) internal {
        address[] memory players = [bob, charlie, dave, eve, frank, grace, heidi, ivan, judy, mallory];
        bytes32 hash = keccak256(abi.encodePacked("relay", index));
        address nextPlayer = (index < 9) ? players[index + 1] : address(0);
        
        vm.prank(players[index]);
        if (index < 9) {
            core.submitRelay(whisperId, hash, nextPlayer);
        } else {
            core.submitRelay(whisperId, hash, mallory);
        }
    }
}