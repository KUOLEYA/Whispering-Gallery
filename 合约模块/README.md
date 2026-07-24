# Whispering Gallery

一个 Web3 社交接力游戏，玩家通过加密方式传递低语，直到第10代后自动公开。

## 游戏机制

1. **玩家 A** 创建一个加密的 Whisper（第0代）
2. **A** 指定下一位玩家（B）
3. **B** 解密上一代内容，修改后传给 **C**
4. 接力继续直到 **第10代**
5. 到达第10代时自动公开内容
6. 所有参与者获得纪念 NFT
7. 押金机制确保参与者按时代理

## 核心功能

### WhisperGalleryCore（游戏状态机）

| 功能 | 说明 |
|------|------|
| 创建 Whisper | 支付押金创建加密低语，指定下一位接力者 |
| 提交接力 | 当前玩家解密并修改内容后传递给下一位 |
| 超时处理 | 任何人可在超时后调用，罚没押金并指定新玩家 |
| 自动公开 | 达到第10代时自动公开并铸造 NFT |
| 状态查询 | 获取 Whisper 详情、接力记录、当前玩家 |

### WhisperVault（押金管理）

| 功能 | 说明 |
|------|------|
| 存入押金 | 创建 Whisper 时为下一位玩家存入押金 |
| 罚没押金 | 超时后罚没押金进入奖励池（仅 Core 调用） |
| 提取奖励 | 提取奖励池资金（仅 Core 调用） |
| 余额查询 | 查询玩家押金余额、奖励池余额 |

### WhisperNFT（纪念 NFT）

| 功能 | 说明 |
|------|------|
| 铸造 NFT | 到达第10代后为所有参与者铸造纪念 NFT |
| 动态 Metadata | Reveal 前显示通用 URI，Reveal 后显示独特 URI |
| 版税支持 | EIP2981 标准，默认 5% 版税 |

## 安全特性

- ✅ ReentrancyGuard（防重入攻击）
- ✅ Pausable（紧急暂停机制）
- ✅ Ownable（合约所有权管理）
- ✅ AccessControl（角色权限控制）
- ✅ 自定义错误（不使用 require(string)）
- ✅ CEI 模式（检查-修改-交互）

## 项目结构

```
合约模块/
├── contracts/
│   ├── src/
│   │   ├── WhisperGalleryCore.sol   # 游戏状态机
│   │   ├── WhisperVault.sol         # 押金管理
│   │   └── WhisperNFT.sol           # NFT 铸造
│   ├── interfaces/                  # 接口定义
│   ├── errors/                      # 自定义错误
│   └── libraries/                   # 工具库
├── test/                            # 测试文件
├── script/                          # 部署脚本
├── hardhat.config.js                # Hardhat 配置
├── foundry.toml                     # Foundry 配置
└── package.json                     # 依赖配置
```

## 测试指南

### 环境准备

```bash
cd 合约模块
npm install
```

### 运行测试

```bash
# 使用 Hardhat 运行测试（推荐）
npx hardhat test

# 使用 Foundry 运行测试
forge test

# 运行测试并生成覆盖率报告
forge coverage
```

### 测试覆盖内容

**核心游戏逻辑（12个测试）**
- 创建 Whisper
- 提交接力
- 非当前玩家禁止接力
- 超时处理
- 超时后继续接力
- 达到10代自动完成
- 为独特参与者铸造 NFT
- 公开后验证状态
- 押金不足验证
- 零地址验证
- 状态查询验证

**押金系统（5个测试）**
- 存入押金
- 通过 Core 罚没押金
- 非 Core 禁止罚没
- 奖励积累验证
- 非 Core 禁止提取奖励

**NFT 系统（5个测试）**
- 通过 Core 铸造 NFT
- Reveal 后 tokenURI
- 版税信息验证（5%）
- 无效代币 ID 验证

**安全机制（3个测试）**
- Core 暂停/恢复
- Vault 暂停/恢复
- NFT 暂停/恢复

**事件测试（7个测试）**
- WhisperCreated、WhisperRelayed、WhisperTimeout、WhisperUnveiled
- StakeDeposited、StakeSlashed、NFTMinted

### 预期结果

```
32 passing (2s)
```

所有测试应全部通过，验证合约的正确性和安全性。

## 部署指南

```bash
# 使用 Foundry 部署
forge script script/DeployWhisperGallery.s.sol --rpc-url <RPC_URL> --broadcast

# 使用 Hardhat 部署
npx hardhat run script/deploy.js --network <network>
```

## 技术栈

- Solidity >= 0.8.24
- OpenZeppelin Contracts
- Foundry
- Hardhat

## 许可证

MIT