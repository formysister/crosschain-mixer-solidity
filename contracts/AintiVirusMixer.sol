// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/Address.sol";

import "./MerkleTreeWithHistory.sol";

interface IVerifier {
    function verifyProof(
        uint[2] calldata _pA,
        uint[2][2] calldata _pB,
        uint[2] calldata _pC,
        uint[6] calldata _pubSignals
    ) external view returns (bool);
}

contract AintiVirusMixer is
    MerkleTreeWithHistory,
    ReentrancyGuard,
    AccessControl
{
    using Address for address;
    using Address for address payable;
    using SafeERC20 for IERC20;

    bytes32 public constant OPERATOR_ROLE = keccak256("OPERATOR_ROLE");

    IVerifier public immutable verifier;
    IERC20Metadata public immutable mixToken;

    uint256 public feeRate; // fee percentage amount for operator
    uint256 public minETHDepositAmount; // Minimum deposit amount for ETH
    uint256 public minTokenDepositAmount; // Minimum deposit amount for token

    // Commitments
    mapping(bytes32 => bool) public commitments;

    // Nullifier mappings
    mapping(bytes32 => bool) public nullifierHashes;

    struct WithdrawalProof {
        uint[2] pA;
        uint[2][2] pB;
        uint[2] pC;
        uint[6] pubSignals;
    }

    uint256 public stakingSeasonPeriod;
    uint256 public currentStakeSeason;

    struct StakeSeason {
        uint256 seasonId;
        uint256 startTimestamp;
        uint256 endTimestamp;
        uint256 totalStakedEthAmount;
        uint256 totalStakedTokenAmount;
        uint256 totalRewardEthAmount;
        uint256 totalRewardTokenAmount;
        uint256 totalEthWeightValue;
        uint256 totalTokenWeightValue;
        bool started;
    }

    struct StakerRecord {
        uint256 seasonId;
        uint256 stakedTimestamp;
        uint256 stakedEthAmount;
        uint256 stakedTokenAmount;
        uint256 ethWeightValue;
        uint256 tokenWeightValue;
    }

    mapping(uint256 => StakeSeason) public stakeSeasons;
    mapping(address => mapping(uint256 => StakerRecord)) public stakeRecords;

    event Deposit(
        bytes32 indexed commitment,
        uint32 leafIndex,
        uint256 timestamp
    );
    event Withdrawal(address to, bytes32 nullifierHash);

    constructor(
        address _token,
        address _verifier,
        address _hasher
    ) MerkleTreeWithHistory(24, IPoseidon(_hasher)) {
        mixToken = IERC20Metadata(_token);

        verifier = IVerifier(_verifier);

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(OPERATOR_ROLE, msg.sender);

        feeRate = 250; // 0.25%

        minETHDepositAmount = 0.01 ether;
        minTokenDepositAmount = 500 * (10 ** mixToken.decimals());

        currentStakeSeason = 1;
        stakingSeasonPeriod = 30 days;

        stakeSeasons[currentStakeSeason] = StakeSeason(
            currentStakeSeason,
            block.timestamp,
            block.timestamp + stakingSeasonPeriod,
            0,
            0,
            0,
            0,
            0,
            0,
            true
        );
    }

    /**
     * @dev Deposits funds (ETH or ERC20 tokens) into the contract for mixing,
     *      supporting multiple modes for simple and bridged mixing operations.
     *      Records the commitment to prevent reuse and handles gas refund calculation.
     * @param _mode The mixing mode (1: ETH to ETH, 2: AINTI ERC20 to AINTI ERC20,
     *              3: ETH to SOL, 4: AINTI SPL to AINTI SPL).
     * @param _amount The amount of ETH or tokens to deposit.
     * @param _commitment A unique commitment hash to track the deposit.
     * @notice Requires sufficient balance and valid mode. Updates deposit and
     *         withdrawal commitments, and calculates gas refund for the transaction.
     * @custom:security Prevents reentrancy attacks during execution.
     */
    function deposit(
        uint256 _mode,
        uint256 _amount,
        bytes32 _commitment
    ) public payable nonReentrant {
        require(!commitments[_commitment], "The commitment has been submitted");

        // Set deposit commitment TRUE
        uint32 insertedIndex = _insert(_commitment);
        commitments[_commitment] = true;

        uint256 fee = (_amount * feeRate) / 100000;

        if (_mode == 1 || _mode == 3) {
            /**
                mode 1 is ETH to ETH (simple mix)
                mode 3 is ETH to SOL (bridged mix)
             */
            require(
                msg.value >= minETHDepositAmount,
                "Deposit amount is under than minimum deposit amount"
            );
            require(msg.value >= _amount, "Insufficient ETH deposit");

            stakeSeasons[currentStakeSeason].totalRewardEthAmount += fee;
        } else if (_mode == 2 || _mode == 4) {
            /**
                mode 2 is AINTI(ERC20) to AINTI(ERC20) (simple mix)
                mode 4 is AINTI(SPL) to AINTI(SPL) (bridged mix)
            */
            require(
                _amount >= minTokenDepositAmount,
                "Deposit amount is under than minimum deposit amount"
            );
            require(
                mixToken.balanceOf(msg.sender) >= _amount,
                "Insufficient ERC20 balance"
            );

            stakeSeasons[currentStakeSeason].totalRewardTokenAmount += fee;

            SafeERC20.safeTransferFrom(
                mixToken,
                msg.sender,
                address(this),
                _amount
            );
        } else {
            revert("Invalid mixing mode");
        }

        emit Deposit(_commitment, insertedIndex, block.timestamp);
    }

    /**
     * @dev Processes a withdrawal of funds (ETH or ERC20 tokens) based on a
     *      zero-knowledge proof, supporting multiple mixing modes. Verifies the proof,
     *      checks nullifier usage, and transfers funds to the recipient while handling fees.
     * @param _proof The withdrawal proof containing public signals and proof components.
     * @param _recipient The address to receive the withdrawn funds.
     * @notice Only callable by accounts with OPERATOR_ROLE. Prevents reentrancy attacks.
     * @custom:non-reentrant Ensures the function cannot be reentered during execution.
     */
    function withdraw(
        WithdrawalProof calldata _proof,
        address payable _recipient
    ) public nonReentrant {
        bytes32 nullifierHash = bytes32(_proof.pubSignals[0]);
        require(
            nullifierHashes[nullifierHash] == false,
            "Nullifier already used"
        );

        require(
            verifier.verifyProof(
                _proof.pA,
                _proof.pB,
                _proof.pC,
                _proof.pubSignals
            ),
            "Invalid withdraw proof"
        );

        require(
            isKnownRoot(bytes32(_proof.pubSignals[3])),
            "Cannot find your merkle root"
        );

        nullifierHashes[nullifierHash] = true;

        uint256 amount = _proof.pubSignals[1];
        uint256 mode = _proof.pubSignals[2];

        uint256 fee = (amount * feeRate) / 100000;

        // Withdrawal process
        if (mode == 1 || mode == 3) {
            /**
                mode 1 is ETH to ETH (simple mix)
                mode 3 is ETH to SOL (bridged mix)
             */
            _recipient.sendValue(amount - fee);
        } else if (mode == 2 || mode == 4) {
            /**
                mode 2 is AINTI(ERC20) to AINTI(ERC20) (simple mix)
                mode 4 is AINTI(SPL) to AINTI(SPL) (bridged mix)
             */
            SafeERC20.safeTransfer(mixToken, _recipient, amount - fee);
        }
    }

    function insertLeafFromSolana(bytes32 _leaf) public onlyRole(OPERATOR_ROLE) nonReentrant {
        require(!commitments[_leaf], "The commitment has been submitted");

        // Set deposit commitment TRUE
        uint32 insertedIndex = _insert(_leaf);
        commitments[_leaf] = true;

        emit Deposit(_leaf, insertedIndex, block.timestamp);
    }

    function stakeEther(uint256 amount) public payable nonReentrant {
        require(
            block.timestamp <= stakeSeasons[currentStakeSeason].endTimestamp,
            "Current staking season expired"
        );
        require(amount <= msg.value, "Invalid staking amount");

        // Increase total staked ETH amount in the current seasoon
        stakeSeasons[currentStakeSeason].totalStakedEthAmount += amount;

        // Calculate and increase user's staking weight value
        uint256 daysLeftTillSeasonEnd = (stakeSeasons[currentStakeSeason]
            .endTimestamp - block.timestamp) / 86400;
        uint256 stakerWeight = amount * daysLeftTillSeasonEnd;

        stakeSeasons[currentStakeSeason].totalEthWeightValue += stakerWeight;

        stakeRecords[msg.sender][currentStakeSeason].stakedEthAmount += amount;
        stakeRecords[msg.sender][currentStakeSeason].stakedTimestamp = block
            .timestamp;
        stakeRecords[msg.sender][currentStakeSeason]
            .seasonId = currentStakeSeason;
        stakeRecords[msg.sender][currentStakeSeason]
            .ethWeightValue += stakerWeight;
    }

    function stakeToken(uint256 amount) public payable nonReentrant {
        require(
            block.timestamp <= stakeSeasons[currentStakeSeason].endTimestamp,
            "Current staking season expired"
        );

        // Transfer token from staker to contract
        SafeERC20.safeTransferFrom(mixToken, msg.sender, address(this), amount);

        // Increase total staked token amount in the current seasoon
        stakeSeasons[currentStakeSeason].totalStakedTokenAmount += amount;

        // Calculate and increase user's staking weight value
        uint256 daysLeftTillSeasonEnd = (stakeSeasons[currentStakeSeason]
            .endTimestamp - block.timestamp) / 86400;
        uint256 stakerWeight = amount * daysLeftTillSeasonEnd;

        stakeSeasons[currentStakeSeason].totalTokenWeightValue += stakerWeight;

        stakeRecords[msg.sender][currentStakeSeason]
            .stakedTokenAmount += amount;
        stakeRecords[msg.sender][currentStakeSeason].stakedTimestamp = block
            .timestamp;
        stakeRecords[msg.sender][currentStakeSeason]
            .seasonId = currentStakeSeason;
        stakeRecords[msg.sender][currentStakeSeason]
            .tokenWeightValue += stakerWeight;
    }

    function claim(uint256 seasonId) public payable nonReentrant {
        require(seasonId <= currentStakeSeason, "Season is not started yet");
        require(
            stakeSeasons[seasonId].endTimestamp < block.timestamp,
            "Current season is still active"
        );

        require(
            stakeRecords[msg.sender][seasonId].ethWeightValue > 0 ||
                stakeRecords[msg.sender][seasonId].tokenWeightValue > 0,
            "No reward to claim"
        );

        if (stakeRecords[msg.sender][seasonId].ethWeightValue > 0) {
            uint256 ethReward = (stakeSeasons[seasonId].totalRewardEthAmount *
                stakeRecords[msg.sender][seasonId].ethWeightValue) /
                stakeSeasons[seasonId].totalEthWeightValue;

            // ETH claim process
            payable(msg.sender).sendValue(ethReward);

            // Reset stake records
            stakeRecords[msg.sender][seasonId].ethWeightValue = 0;
        }

        if (stakeRecords[msg.sender][seasonId].tokenWeightValue > 0) {
            uint256 tokenReward = (stakeSeasons[seasonId]
                .totalRewardTokenAmount *
                stakeRecords[msg.sender][seasonId].tokenWeightValue) /
                stakeSeasons[seasonId].totalTokenWeightValue;

            // Token claim process
            SafeERC20.safeTransfer(mixToken, msg.sender, tokenReward);

            // Reset stake records
            stakeRecords[msg.sender][seasonId].tokenWeightValue = 0;
        }
    }

    function unstake(uint256 seasonId) public payable nonReentrant {
        require(
            seasonId <= currentStakeSeason,
            "Stake season is not started yet"
        );
        require(
            stakeSeasons[seasonId].endTimestamp < block.timestamp,
            "Current season is still active"
        );

        require(
            stakeRecords[msg.sender][seasonId].stakedEthAmount > 0 ||
                stakeRecords[msg.sender][seasonId].stakedTokenAmount > 0,
            "No staked balance to unstake"
        );

        if (stakeRecords[msg.sender][seasonId].stakedEthAmount > 0) {
            // Unstaking process
            payable(msg.sender).sendValue(stakeRecords[msg.sender][seasonId].stakedEthAmount);

            // Reset stake record
            stakeRecords[msg.sender][seasonId].stakedEthAmount = 0;
        }

        if (stakeRecords[msg.sender][seasonId].stakedTokenAmount > 0) {
            // Unstaking process
            SafeERC20.safeTransfer(mixToken, msg.sender, stakeRecords[msg.sender][seasonId].stakedTokenAmount);

            // Reset stake record
            stakeRecords[msg.sender][seasonId].stakedTokenAmount = 0;
        }
    }

    function startStakeSeason() public onlyRole(OPERATOR_ROLE) {
        require(
            stakeSeasons[currentStakeSeason].endTimestamp < block.timestamp,
            "Current season is still active"
        );

        // Transfer current season's data to next season
        stakeSeasons[currentStakeSeason + 1] = stakeSeasons[currentStakeSeason];

        stakeSeasons[currentStakeSeason + 1].startTimestamp = block.timestamp;
        stakeSeasons[currentStakeSeason + 1].endTimestamp =
            block.timestamp +
            stakingSeasonPeriod;
        stakeSeasons[currentStakeSeason + 1].started = true;

        currentStakeSeason++;
    }

    function setMinETHDepositValue(
        uint256 _value
    ) external onlyRole(OPERATOR_ROLE) {
        require(minETHDepositAmount != _value, "Can not set as current value");
        minETHDepositAmount = _value;
    }

    function setMinTokenDepositValue(
        uint256 _value
    ) external onlyRole(OPERATOR_ROLE) {
        require(
            minTokenDepositAmount != _value,
            "Can not set as current value"
        );
        minTokenDepositAmount = _value;
    }

    /**
     * @dev Updates the fee amount for ERC20-based withdrawals, ensuring the new
     *      value is different from the current one.
     * @param _fee The new fee amount.
     * @notice Only callable by accounts with OPERATOR_ROLE.
     */
    function setFeeRate(uint256 _fee) external onlyRole(OPERATOR_ROLE) {
        require(
            feeRate != _fee,
            "New value must not be same with current value"
        );
        feeRate = _fee;
    }

    function getCurrentStakeSeason() public view returns(uint256) {
        return currentStakeSeason;
    }

    receive() external payable {}
}
