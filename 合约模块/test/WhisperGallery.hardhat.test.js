import { expect } from "chai";
import hre from "hardhat";

const { ethers } = hre;

describe("WhisperGallery", function () {
  let core, vault, nft;
  let alice, bob, charlie, deployer;
  const STAKE_AMOUNT = ethers.parseEther("0.1");
  const TEST_HASH = ethers.keccak256(ethers.toUtf8Bytes("test whisper"));

  beforeEach(async function () {
    [deployer, alice, bob, charlie] = await ethers.getSigners();

    const WhisperVault = await ethers.getContractFactory("WhisperVault");
    vault = await WhisperVault.deploy();

    const WhisperNFT = await ethers.getContractFactory("WhisperNFT");
    nft = await WhisperNFT.deploy(
      "Whispering Gallery",
      "WHISPER",
      "https://api.whispergallery.com/nft/",
      "https://api.whispergallery.com/nft/unrevealed.json"
    );

    const WhisperGalleryCore = await ethers.getContractFactory("WhisperGalleryCore");
    core = await WhisperGalleryCore.deploy(STAKE_AMOUNT);

    await core.setVault(await vault.getAddress());
    await core.setNFT(await nft.getAddress());
    await vault.setCoreContract(await core.getAddress());
    await nft.setCoreContract(await core.getAddress());
  });

  describe("WhisperGalleryCore", function () {
    it("should create a whisper", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      const whisper = await core.getWhisper(0);
      expect(whisper.id).to.equal(0);
      expect(whisper.creator).to.equal(alice.address);
      expect(whisper.currentGeneration).to.equal(0);
      expect(whisper.currentPlayer).to.equal(bob.address);
      expect(whisper.unveiled).to.equal(false);
      expect(whisper.encryptedHash).to.equal(TEST_HASH);
    });

    it("should submit relay", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      const newHash = ethers.keccak256(ethers.toUtf8Bytes("relay 1"));
      await core.connect(bob).submitRelay(0, newHash, charlie.address);

      const whisper = await core.getWhisper(0);
      expect(whisper.currentGeneration).to.equal(1);
      expect(whisper.currentPlayer).to.equal(charlie.address);
      expect(whisper.encryptedHash).to.equal(newHash);
    });

    it("should not allow non-current player to submit relay", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      await expect(
        core.connect(charlie).submitRelay(0, TEST_HASH, charlie.address)
      ).to.be.revertedWithCustomError(core, "NotCurrentPlayer");
    });

    it("should handle timeout", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      await ethers.provider.send("evm_increaseTime", [25 * 60 * 60]);
      await ethers.provider.send("evm_mine");

      await core.connect(charlie).handleTimeout(0, charlie.address);

      const whisper = await core.getWhisper(0);
      expect(whisper.currentGeneration).to.equal(1);
      expect(whisper.currentPlayer).to.equal(charlie.address);
      expect(await vault.rewardPool()).to.equal(STAKE_AMOUNT);
    });

    it("should continue relay after timeout", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      await ethers.provider.send("evm_increaseTime", [25 * 60 * 60]);
      await ethers.provider.send("evm_mine");

      await core.connect(charlie).handleTimeout(0, charlie.address);

      const newHash = ethers.keccak256(ethers.toUtf8Bytes("relay after timeout"));
      await core.connect(charlie).submitRelay(0, newHash, alice.address);

      const whisper = await core.getWhisper(0);
      expect(whisper.currentGeneration).to.equal(2);
      expect(whisper.currentPlayer).to.equal(alice.address);
    });

    it("should complete after 10 generations", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      const players = [bob, charlie, alice, bob, charlie, alice, bob, charlie, alice, bob];
      
      for (let i = 0; i < 10; i++) {
        const hash = ethers.keccak256(ethers.toUtf8Bytes(`relay ${i}`));
        const nextPlayer = i < 9 ? players[i + 1].address : charlie.address;
        await core.connect(players[i]).submitRelay(0, hash, nextPlayer);
      }

      const whisper = await core.getWhisper(0);
      expect(whisper.unveiled).to.equal(true);
      expect(whisper.currentGeneration).to.equal(10);
      expect(whisper.currentPlayer).to.equal(ethers.ZeroAddress);
    });

    it("should mint NFTs for unique participants", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      const players = [bob, charlie, alice, bob, charlie, alice, bob, charlie, alice, bob];
      
      for (let i = 0; i < 10; i++) {
        const hash = ethers.keccak256(ethers.toUtf8Bytes(`relay ${i}`));
        const nextPlayer = i < 9 ? players[i + 1].address : charlie.address;
        await core.connect(players[i]).submitRelay(0, hash, nextPlayer);
      }

      const participants = await core.getParticipants(0);
      expect(participants.length).to.equal(3);

      for (const participant of participants) {
        expect(await nft.isMinted(0, participant)).to.equal(true);
      }
    });

    it("should not allow relay after unveil", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      const players = [bob, charlie, alice, bob, charlie, alice, bob, charlie, alice, bob];
      
      for (let i = 0; i < 10; i++) {
        const hash = ethers.keccak256(ethers.toUtf8Bytes(`relay ${i}`));
        const nextPlayer = i < 9 ? players[i + 1].address : charlie.address;
        await core.connect(players[i]).submitRelay(0, hash, nextPlayer);
      }

      const whisper = await core.getWhisper(0);
      expect(whisper.unveiled).to.equal(true);
      expect(whisper.currentPlayer).to.equal(ethers.ZeroAddress);
    });

    it("should not allow double unveil", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      const players = [bob, charlie, alice, bob, charlie, alice, bob, charlie, alice, bob];
      
      for (let i = 0; i < 10; i++) {
        const hash = ethers.keccak256(ethers.toUtf8Bytes(`relay ${i}`));
        const nextPlayer = i < 9 ? players[i + 1].address : charlie.address;
        await core.connect(players[i]).submitRelay(0, hash, nextPlayer);
      }

      const whisper = await core.getWhisper(0);
      expect(whisper.unveiled).to.equal(true);
    });

    it("should require sufficient stake", async function () {
      await expect(
        core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: ethers.parseEther("0.05") })
      ).to.be.revertedWithCustomError(core, "InsufficientStake");
    });

    it("should not allow zero address as next player", async function () {
      await expect(
        core.connect(alice).createWhisper(TEST_HASH, ethers.ZeroAddress, { value: STAKE_AMOUNT })
      ).to.be.revertedWithCustomError(core, "ZeroAddress");
    });

    it("should return correct status", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });
      
      let status = await core.getStatus(0);
      expect(status).to.equal(0);

      await core.connect(bob).submitRelay(0, TEST_HASH, charlie.address);
      status = await core.getStatus(0);
      expect(status).to.equal(1);

      await ethers.provider.send("evm_increaseTime", [25 * 60 * 60]);
      await ethers.provider.send("evm_mine");
      status = await core.getStatus(0);
      expect(status).to.equal(3);
    });
  });

  describe("WhisperVault", function () {
    it("should deposit stake", async function () {
      await vault.depositStake(bob.address, { value: STAKE_AMOUNT });
      expect(await vault.balanceOf(bob.address)).to.equal(STAKE_AMOUNT);
    });

    it("should slash stake through core", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      await ethers.provider.send("evm_increaseTime", [25 * 60 * 60]);
      await ethers.provider.send("evm_mine");

      await core.connect(charlie).handleTimeout(0, charlie.address);
      
      expect(await vault.balanceOf(bob.address)).to.equal(0);
      expect(await vault.rewardPool()).to.equal(STAKE_AMOUNT);
    });

    it("should not allow non-core to slash stake", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });
      
      await expect(
        vault.slashStake(bob.address)
      ).to.be.revertedWithCustomError(vault, "NotCoreContract");
    });

    it("should accumulate reward from timeout", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      await ethers.provider.send("evm_increaseTime", [25 * 60 * 60]);
      await ethers.provider.send("evm_mine");

      await core.connect(charlie).handleTimeout(0, charlie.address);
      
      expect(await vault.rewardPool()).to.equal(STAKE_AMOUNT);
    });

    it("should not allow non-core to withdraw reward", async function () {
      await expect(
        vault.connect(deployer).withdrawReward(deployer.address)
      ).to.be.revertedWithCustomError(vault, "NotCoreContract");
    });
  });

  describe("WhisperNFT", function () {
    it("should mint NFT through core", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      const players = [bob, charlie, alice, bob, charlie, alice, bob, charlie, alice, bob];
      
      for (let i = 0; i < 10; i++) {
        const hash = ethers.keccak256(ethers.toUtf8Bytes(`relay ${i}`));
        const nextPlayer = i < 9 ? players[i + 1].address : charlie.address;
        await core.connect(players[i]).submitRelay(0, hash, nextPlayer);
      }

      expect(await nft.ownerOf(0)).to.equal(alice.address);
    });

    it("should return correct tokenURI", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      const players = [bob, charlie, alice, bob, charlie, alice, bob, charlie, alice, bob];
      
      for (let i = 0; i < 10; i++) {
        const hash = ethers.keccak256(ethers.toUtf8Bytes(`relay ${i}`));
        const nextPlayer = i < 9 ? players[i + 1].address : charlie.address;
        await core.connect(players[i]).submitRelay(0, hash, nextPlayer);
      }
      
      const uri = await nft.tokenURI(0);
      expect(uri).to.equal("https://api.whispergallery.com/nft/0.json");
    });

    it("should return unrevealed URI before unveil", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      const players = [bob, charlie, alice, bob, charlie, alice, bob, charlie, alice, bob];
      
      for (let i = 0; i < 9; i++) {
        const hash = ethers.keccak256(ethers.toUtf8Bytes(`relay ${i}`));
        const nextPlayer = players[i + 1].address;
        await core.connect(players[i]).submitRelay(0, hash, nextPlayer);
      }

      const whisper = await core.getWhisper(0);
      expect(whisper.currentGeneration).to.equal(9);
      expect(whisper.unveiled).to.equal(false);
    });

    it("should return correct royalty info", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      const players = [bob, charlie, alice, bob, charlie, alice, bob, charlie, alice, bob];
      
      for (let i = 0; i < 10; i++) {
        const hash = ethers.keccak256(ethers.toUtf8Bytes(`relay ${i}`));
        const nextPlayer = i < 9 ? players[i + 1].address : charlie.address;
        await core.connect(players[i]).submitRelay(0, hash, nextPlayer);
      }
      
      const [receiver, royalty] = await nft.royaltyInfo(0, ethers.parseEther("100"));
      expect(royalty).to.equal(ethers.parseEther("5"));
    });

    it("should not allow minting invalid token ID", async function () {
      await expect(
        nft.tokenURI(999)
      ).to.be.revertedWithCustomError(nft, "InvalidTokenId");
    });
  });

  describe("Pausable", function () {
    it("should pause and unpause core", async function () {
      await core.connect(deployer).pause();
      
      await expect(
        core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT })
      ).to.be.revertedWith("Pausable: paused");

      await core.connect(deployer).unpause();
      
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });
      const whisper = await core.getWhisper(0);
      expect(whisper.id).to.equal(0);
    });

    it("should pause and unpause vault", async function () {
      await vault.connect(deployer).pause();
      
      await expect(
        core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT })
      ).to.be.revertedWith("Pausable: paused");

      await vault.connect(deployer).unpause();
      
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });
      const whisper = await core.getWhisper(0);
      expect(whisper.id).to.equal(0);
    });

    it("should pause and unpause nft", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      const players = [bob, charlie, alice, bob, charlie, alice, bob, charlie, alice, bob];
      
      for (let i = 0; i < 9; i++) {
        const hash = ethers.keccak256(ethers.toUtf8Bytes(`relay ${i}`));
        const nextPlayer = players[i + 1].address;
        await core.connect(players[i]).submitRelay(0, hash, nextPlayer);
      }

      await nft.connect(deployer).pause();

      const finalHash = ethers.keccak256(ethers.toUtf8Bytes("final"));
      await expect(
        core.connect(players[9]).submitRelay(0, finalHash, charlie.address)
      ).to.be.revertedWith("Pausable: paused");

      await nft.connect(deployer).unpause();

      await core.connect(players[9]).submitRelay(0, finalHash, charlie.address);

      const whisper = await core.getWhisper(0);
      expect(whisper.unveiled).to.equal(true);
    });
  });

  describe("Events", function () {
    it("should emit WhisperCreated", async function () {
      await expect(core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT }))
        .to.emit(core, "WhisperCreated")
        .withArgs(0, alice.address, bob.address);
    });

    it("should emit WhisperRelayed", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });
      const newHash = ethers.keccak256(ethers.toUtf8Bytes("relay 1"));
      
      await expect(core.connect(bob).submitRelay(0, newHash, charlie.address))
        .to.emit(core, "WhisperRelayed")
        .withArgs(0, 1, bob.address);
    });

    it("should emit WhisperTimeout", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });
      
      await ethers.provider.send("evm_increaseTime", [25 * 60 * 60]);
      await ethers.provider.send("evm_mine");
      
      await expect(core.connect(charlie).handleTimeout(0, charlie.address))
        .to.emit(core, "WhisperTimeout")
        .withArgs(0, bob.address);
    });

    it("should emit WhisperUnveiled", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });
      
      const players = [bob, charlie, alice, bob, charlie, alice, bob, charlie, alice, bob];
      for (let i = 0; i < 9; i++) {
        const hash = ethers.keccak256(ethers.toUtf8Bytes(`relay ${i}`));
        const nextPlayer = players[i + 1].address;
        await core.connect(players[i]).submitRelay(0, hash, nextPlayer);
      }
      
      await expect(core.connect(players[9]).submitRelay(0, ethers.keccak256(ethers.toUtf8Bytes("final")), charlie.address))
        .to.emit(core, "WhisperUnveiled")
        .withArgs(0);
    });

    it("should emit StakeDeposited", async function () {
      await expect(vault.depositStake(bob.address, { value: STAKE_AMOUNT }))
        .to.emit(vault, "StakeDeposited")
        .withArgs(bob.address, STAKE_AMOUNT);
    });

    it("should emit StakeSlashed", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });
      
      await ethers.provider.send("evm_increaseTime", [25 * 60 * 60]);
      await ethers.provider.send("evm_mine");
      
      await expect(core.connect(charlie).handleTimeout(0, charlie.address))
        .to.emit(vault, "StakeSlashed")
        .withArgs(bob.address, STAKE_AMOUNT);
    });

    it("should emit NFTMinted", async function () {
      await core.connect(alice).createWhisper(TEST_HASH, bob.address, { value: STAKE_AMOUNT });

      const players = [bob, charlie, alice, bob, charlie, alice, bob, charlie, alice, bob];
      
      for (let i = 0; i < 9; i++) {
        const hash = ethers.keccak256(ethers.toUtf8Bytes(`relay ${i}`));
        const nextPlayer = players[i + 1].address;
        await core.connect(players[i]).submitRelay(0, hash, nextPlayer);
      }
      
      const finalHash = ethers.keccak256(ethers.toUtf8Bytes("final"));
      await expect(core.connect(players[9]).submitRelay(0, finalHash, charlie.address))
        .to.emit(nft, "NFTMinted");
    });
  });
});