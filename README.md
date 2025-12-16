# 🛡️ CrossChainMixer – Smart Contract (Ethereum)

A privacy-preserving, non-custodial mixer smart contract that enables anonymous transactions using zero-knowledge proofs (zk-SNARKs) and includes an integrated staking reward system.

---

## 📋 Table of Contents

- [Overview](#-overview)
- [Key Features](#-key-features)
- [Architecture](#-architecture)
- [Smart Contracts](#-smart-contracts)
- [How It Works](#-how-it-works)
- [Installation](#-installation)
- [Usage](#-usage)
- [Security Features](#-security-features)
- [Configuration](#-configuration)
- [Testing](#-testing)
- [Deployment](#-deployment)
- [Contributing](#-contributing)
- [License](#-license)

---

## ⚙️ Overview

The **CrossChainMixer** is a Solidity smart contract that implements a privacy-preserving mixer protocol. It allows users to deposit ETH or ERC20 tokens and withdraw them to different addresses without revealing the link between deposits and withdrawals. The contract uses:

- **zk-SNARKs (Groth16)** for zero-knowledge proof verification
- **Poseidon hash function** for efficient Merkle tree operations
- **Merkle tree structure** (24 levels) for commitment management
- **Staking reward system** with season-based distribution

---

## ✨ Key Features

### 🔐 Privacy & Anonymity
- **Zero-knowledge proofs**: Withdrawals require valid zk-SNARK proofs
- **Commitment scheme**: Deposits are recorded as commitments in a Merkle tree
- **Nullifier system**: Prevents double-spending while maintaining anonymity
- **No linkability**: Deposits and withdrawals cannot be linked on-chain

### 💰 Dual Asset Support
- **ETH deposits/withdrawals**: Native Ethereum support
- **ERC20 token support**: Compatible with any ERC20 token (configurable)
- **Minimum deposit limits**: Configurable minimum amounts for both asset types

### 🎁 Staking & Rewards
- **Season-based staking**: Time-bound staking periods (default: 30 days)
- **Weight-based rewards**: Rewards distributed based on staking amount and duration
- **Dual asset staking**: Stake ETH or tokens separately
- **Fee distribution**: Deposit fees are distributed as staking rewards

### 🛡️ Security
- **Reentrancy protection**: OpenZeppelin ReentrancyGuard
- **Access control**: Role-based permissions for operators
- **Safe token transfers**: OpenZeppelin SafeERC20 for secure token handling
- **Merkle root history**: Tracks last 20 Merkle roots for proof validation

---

## 🏗️ Architecture

### Contract Inheritance

```
CrossChainMixer
├── MerkleTreeWithHistory (24 levels)
├── ReentrancyGuard
└── AccessControl
```

### Core Components

1. **MerkleTreeWithHistory**: Manages the Merkle tree structure using Poseidon hashing
2. **IVerifier**: Interface for zk-SNARK proof verification (Groth16)
3. **Staking System**: Season-based reward distribution mechanism

---

## 📄 Smart Contracts

### `CrossChainMixer.sol`

Main contract implementing the mixer functionality.

**Key State Variables:**
- `verifier`: Immutable zk-SNARK verifier contract
- `mixToken`: Immutable ERC20 token address
- `feeRate`: Fee percentage (default: 250 = 0.25%)
- `minETHDepositAmount`: Minimum ETH deposit (default: 0.01 ETH)
- `minTokenDepositAmount`: Minimum token deposit (default: 500 tokens)
- `stakingSeasonPeriod`: Duration of each staking season (default: 30 days)

**Key Functions:**

#### Deposit Functions
- `deposit(uint256 _mode, uint256 _amount, bytes32 _commitment)`: Deposit ETH or tokens with a commitment
  - `_mode`: `MODE_ETH` (1) or `MODE_TOKEN` (2)
  - `_amount`: Amount to deposit (excluding fee)
  - `_commitment`: Commitment hash for the deposit

#### Withdrawal Functions
- `withdraw(WithdrawalProof calldata _proof, address payable _recipient)`: Withdraw using zk-SNARK proof
  - `_proof`: Contains zk-SNARK proof components (pA, pB, pC, pubSignals)
  - `_recipient`: Address to receive the withdrawal

#### Staking Functions
- `stakeEther(uint256 amount)`: Stake ETH in the current season
- `stakeToken(uint256 amount)`: Stake tokens in the current season
- `claimEth(uint256 seasonId)`: Claim ETH rewards for a completed season
- `claimToken(uint256 seasonId)`: Claim token rewards for a completed season
- `unstakeEth()`: Unstake ETH and receive back the staked amount
- `unstakeToken()`: Unstake tokens and receive back the staked amount

#### Admin Functions (Operator Role)
- `setMinETHDepositValue(uint256 _value)`: Update minimum ETH deposit
- `setMinTokenDepositValue(uint256 _value)`: Update minimum token deposit
- `setFeeRate(uint256 _fee)`: Update fee rate (in basis points, e.g., 250 = 0.25%)
- `setStakingSeasonPeriod(uint256 _period)`: Update staking season duration
- `startStakeSeason()`: Start a new staking season

#### View Functions
- `getCurrentStakeSeason()`: Get the current staking season ID
- `calculateDepositAmount(uint256 _amount)`: Calculate total deposit amount including fees

### `MerkleTreeWithHistory.sol`

Manages the Merkle tree structure with Poseidon hashing.

**Features:**
- 24-level Merkle tree (supports up to 16,777,216 leaves)
- Root history tracking (last 20 roots)
- Efficient zero-value computation for Poseidon hashing

### `Poseidon.sol`

Implements the Poseidon hash function for Merkle tree operations.

### `Verifier.sol`

Groth16 zk-SNARK verifier contract (generated from Circom circuit).

---

## 🔄 How It Works

### Deposit Flow

1. **Generate Commitment**: User generates a commitment hash off-chain
2. **Deposit**: User calls `deposit()` with:
   - Mode (ETH or Token)
   - Amount (excluding fee)
   - Commitment hash
3. **Tree Insertion**: Contract inserts commitment into Merkle tree
4. **Fee Collection**: Fee is calculated and added to staking rewards
5. **Event Emission**: `Deposit` event emitted with commitment and leaf index

### Withdrawal Flow

1. **Generate Proof**: User generates zk-SNARK proof off-chain proving:
   - Knowledge of the commitment
   - Valid Merkle tree path
   - Correct nullifier hash
   - Amount and mode match
2. **Verify Proof**: Contract verifies the proof using the verifier
3. **Check Nullifier**: Ensures the nullifier hasn't been used before
4. **Check Root**: Validates the Merkle root is in history
5. **Withdraw**: Transfers funds to recipient address
6. **Mark Nullifier**: Records nullifier to prevent reuse

### Staking Flow

1. **Stake**: User stakes ETH or tokens during an active season
2. **Weight Calculation**: Weight = `amount × days_remaining_in_season`
3. **Reward Accumulation**: Deposit fees accumulate in the season's reward pool
4. **Claim**: After season ends, users claim rewards proportional to their weight
5. **Unstake**: Users can unstake at any time (forfeits remaining rewards)

---

## 🚀 Installation

### Prerequisites

- **Node.js** (v14 or higher)
- **npm** or **yarn**
- **Hardhat** (v2.22.19+)
- **Ethereum wallet** (e.g., MetaMask)

### Setup

1. **Clone the repository**:
   ```bash
   git clone https://github.com/formysister/crosschain-mixer-solidity.git
   cd crosschain-mixer-solidity
   ```

2. **Install dependencies**:
   ```bash
   npm install
   # or
   yarn install
   ```

3. **Configure environment**:
   Create a `.env` file in the root directory:
   ```env
   PRIVKEY=your_private_key_here
   ```

4. **Compile contracts**:
   ```bash
   npx hardhat compile
   ```

---

## 📖 Usage

### Calculating Deposit Amount

Before depositing, calculate the total amount needed (including fees):

```solidity
uint256 amount = 1 ether;
uint256 totalAmount = mixer.calculateDepositAmount(amount);
```

### Depositing ETH

```solidity
bytes32 commitment = // Generate commitment off-chain
uint256 amount = 1 ether; // Amount excluding fee
mixer.deposit{value: totalAmount}(MODE_ETH, amount, commitment);
```

### Depositing Tokens

```solidity
bytes32 commitment = // Generate commitment off-chain
uint256 amount = 1000 * 10**18; // Amount excluding fee
// Approve token transfer first
token.approve(address(mixer), mixer.calculateDepositAmount(amount));
mixer.deposit(MODE_TOKEN, amount, commitment);
```

### Withdrawing

```solidity
WithdrawalProof memory proof = // Generate proof off-chain
address payable recipient = // Recipient address
mixer.withdraw(proof, recipient);
```

### Staking

```solidity
// Stake ETH
mixer.stakeEther{value: 1 ether}(1 ether);

// Stake Tokens
token.approve(address(mixer), 1000 * 10**18);
mixer.stakeToken(1000 * 10**18);
```

### Claiming Rewards

```solidity
uint256 seasonId = mixer.getCurrentStakeSeason() - 1; // Previous season
mixer.claimEth(seasonId);
mixer.claimToken(seasonId);
```

---

## 🔒 Security Features

### Reentrancy Protection
- All state-changing functions use `nonReentrant` modifier
- OpenZeppelin `ReentrancyGuard` implementation

### Access Control
- Role-based access using OpenZeppelin `AccessControl`
- `OPERATOR_ROLE` for administrative functions
- `DEFAULT_ADMIN_ROLE` for role management

### Safe Token Handling
- `SafeERC20` for all token transfers
- Prevents token contract vulnerabilities

### Nullifier System
- Each withdrawal uses a unique nullifier hash
- Prevents double-spending attacks
- Nullifiers are permanently recorded

### Merkle Root Validation
- Only valid historical roots accepted
- Prevents proof replay attacks
- Maintains last 20 roots

### Commitment Uniqueness
- Duplicate commitments rejected
- Prevents commitment reuse

---

## ⚙️ Configuration

### Default Parameters

| Parameter | Default Value | Description |
|-----------|--------------|-------------|
| `feeRate` | 250 | 0.25% fee (in basis points) |
| `minETHDepositAmount` | 0.01 ETH | Minimum ETH deposit |
| `minTokenDepositAmount` | 500 tokens | Minimum token deposit |
| `stakingSeasonPeriod` | 30 days | Duration of each staking season |
| `Merkle Tree Levels` | 24 | Supports ~16.7M deposits |
| `Root History Size` | 20 | Last 20 Merkle roots tracked |

### Updating Configuration

Only addresses with `OPERATOR_ROLE` can update configuration:

```solidity
// Update minimum ETH deposit
mixer.setMinETHDepositValue(0.02 ether);

// Update minimum token deposit
mixer.setMinTokenDepositValue(1000 * 10**18);

// Update fee rate (250 = 0.25%)
mixer.setFeeRate(300); // 0.3%

// Update staking season period
mixer.setStakingSeasonPeriod(60 days);
```

---

## 🧪 Testing

Run the test suite:

```bash
npx hardhat test
```

Run tests with gas reporting:

```bash
REPORT_GAS=true npx hardhat test
```

Run tests with coverage:

```bash
npx hardhat coverage
```

---

## 🚢 Deployment

### Using Hardhat Ignition

The project uses Hardhat Ignition for deployment management.

1. **Configure network** in `hardhat.config.ts`:
   ```typescript
   networks: {
     mainnet: {
       url: "https://mainnet.infura.io/v3/YOUR_API_KEY",
       accounts: [process.env.PRIVKEY],
     }
   }
   ```

2. **Deploy contracts**:
   ```bash
   npx hardhat ignition deploy ignition/modules/Mixer.ts --network mainnet
   ```

### Deployment Order

1. **Token Contract** (`ERC20Standard`)
2. **Poseidon Contract** (`Poseidon`)
3. **Verifier Contract** (`Groth16Verifier`)
4. **Mixer Contract** (`CrossChainMixer`)

### Constructor Parameters

```solidity
constructor(
    address _token,      // ERC20 token address
    address _verifier,   // zk-SNARK verifier address
    address _hasher      // Poseidon hasher address
)
```

---

## 📁 Repository Structure

```
crosschain-mixer-solidity/
├── contracts/
│   ├── CrossChainMixer.sol      # Main mixer contract
│   ├── MerkleTreeWithHistory.sol # Merkle tree implementation
│   ├── Poseidon.sol              # Poseidon hash function
│   ├── Verifier.sol              # zk-SNARK verifier
│   └── Token.sol                 # ERC20 token contract
├── ignition/
│   └── modules/
│       ├── Mixer.ts              # Deployment module
│       └── Token.ts              # Token deployment
├── test/
│   └── total.ts                  # Test suite
├── utils/
│   └── index.ts                  # Utility functions
├── zksnark/
│   ├── proof.wasm                # zk-SNARK circuit WASM
│   ├── proof_final.zkey          # Proving key
│   └── proof_verification_key.json # Verification key
├── hardhat.config.ts             # Hardhat configuration
├── package.json                  # Dependencies
└── README.md                     # This file
```

---

## 🔍 Events

### Deposit Event
```solidity
event Deposit(
    bytes32 indexed commitment,
    uint32 leafIndex,
    uint256 timestamp
);
```

### Withdrawal Event
```solidity
event Withdrawal(
    address to,
    bytes32 nullifierHash
);
```

---

## ⚠️ Security Considerations

### Important Notes

- **Secret Management**: Users must securely store their secret values (nullifiers, commitments). Losing them means losing access to funds.
- **Smart Contract Audits**: Ensure contracts are audited by reputable security firms before deploying to mainnet.
- **Proof Generation**: zk-SNARK proofs must be generated correctly off-chain. Invalid proofs will be rejected.
- **Front-End Security**: Implement proper security measures in the front-end application to protect user secrets.
- **Operator Trust**: Operators can adjust fees and parameters. Users should monitor operator actions.

### Best Practices

1. **Test Thoroughly**: Test all functionality on testnets before mainnet deployment
2. **Audit Contracts**: Engage professional auditors for security reviews
3. **Monitor Events**: Track `Deposit` and `Withdrawal` events for analytics
4. **Verify Proofs**: Ensure zk-SNARK proofs are generated correctly
5. **Secure Secrets**: Never expose nullifiers or commitments publicly

---

## 🤝 Contributing

We welcome contributions! Please follow these steps:

1. **Fork the repository**
2. **Create a feature branch**:
   ```bash
   git checkout -b feature/your-feature-name
   ```
3. **Make your changes** and ensure tests pass
4. **Commit your changes**:
   ```bash
   git commit -m "Add your message here"
   ```
5. **Push to your fork**:
   ```bash
   git push origin feature/your-feature-name
   ```
6. **Create a pull request**

### Contribution Guidelines

- Follow Solidity style guide
- Write comprehensive tests
- Update documentation as needed
- Ensure all tests pass before submitting PR

---

## 📄 License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.

---

## 📞 Support

For questions, issues, or contributions, please open an issue on GitHub.

---

## 🙏 Acknowledgments

- OpenZeppelin for security libraries
- Circom for zk-SNARK circuit framework
- Hardhat for development environment
- Poseidon hash function implementation

---

**⚠️ Disclaimer**: This software is provided "as is" without warranty. Use at your own risk. Always conduct thorough security audits before deploying to mainnet.
