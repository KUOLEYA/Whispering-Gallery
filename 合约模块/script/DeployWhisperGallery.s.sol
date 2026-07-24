// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../contracts/src/WhisperGalleryCore.sol";
import "../contracts/src/WhisperVault.sol";
import "../contracts/src/WhisperNFT.sol";

contract DeployWhisperGallery is Script {
    function run() external {
        vm.startBroadcast();

        WhisperVault vault = new WhisperVault();
        
        WhisperNFT nft = new WhisperNFT(
            "Whispering Gallery",
            "WHISPER",
            "https://api.whispergallery.com/nft/",
            "https://api.whispergallery.com/nft/unrevealed.json"
        );
        
        uint256 stakeAmount = 0.1 ether;
        WhisperGalleryCore core = new WhisperGalleryCore(stakeAmount);

        core.setVault(address(vault));
        core.setNFT(address(nft));
        
        vault.setCoreContract(address(core));
        nft.setCoreContract(address(core));

        console.log("WhisperVault deployed at:", address(vault));
        console.log("WhisperNFT deployed at:", address(nft));
        console.log("WhisperGalleryCore deployed at:", address(core));

        vm.stopBroadcast();
    }
}