// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/// @title SakuRegistry - Simplified Phone Hash Registry
/// @notice Maps phone numbers to wallet addresses with USDC transfers and simple Amplop (Red Envelope)
/// @dev Off-chain: Random distribution, QR generation, metadata storage
///      On-chain: Fund storage, transfers, basic validations only
contract SakuRegistry is Ownable, ReentrancyGuard {
    // ============================================================
    // STATE VARIABLES
    // ============================================================

    IERC20 public immutable usdcToken;

    /// @notice Phone hash (keccak256) => wallet address
    mapping(bytes32 => address) public phoneToAccount;

    /// @notice Phone hash => registration timestamp
    mapping(bytes32 => uint256) public registrationTime;

    /// @notice Amplop ID => creator address (for refund validation)
    mapping(bytes32 => address) public amplopCreators;

    /// @notice Amplop ID => total amount
    mapping(bytes32 => uint256) public amplopTotalAmounts;

    /// @notice Amplop ID => claimed amount (tracking for refund)
    mapping(bytes32 => uint256) public amplopClaimedAmounts;

    /// @notice Amplop ID => expiry timestamp
    mapping(bytes32 => uint256) public amplopExpiry;

    /// @notice Amplop ID => exists flag
    mapping(bytes32 => bool) public amplopExists;

    // ============================================================
    // CONSTANTS
    // ============================================================

    uint256 public constant REGISTRATION_BONUS = 0.001 ether;
    uint256 public constant WITHDRAW_FEE_BPS = 100; // 1%
    uint256 public constant AMPLOP_EXPIRY = 1 days;

    // ============================================================
    // EVENTS
    // ============================================================

    event Registered(bytes32 indexed phoneHash, address account, uint256 timestamp);
    event RegistrationBonusSent(bytes32 indexed phoneHash, address indexed recipient, uint256 amount);
    event Transferred(bytes32 indexed receiverHash, address sender, address receiver, uint256 amount);
    event ToppedUp(bytes32 indexed phoneHash, address indexed wallet, uint256 amount);
    event Withdrawn(bytes32 indexed phoneHash, address indexed wallet, uint256 amount, uint256 fee);
    event AmplopCreated(bytes32 indexed amplopId, address indexed creator, uint256 totalAmount, uint256 maxWinners, uint256 expiry);
    event AmplopClaimed(bytes32 indexed amplopId, address indexed claimer, uint256 amount);
    event AmplopRefunded(bytes32 indexed amplopId, address indexed creator, uint256 remainingAmount);

    // ============================================================
    // CUSTOM ERRORS
    // ============================================================

    error AlreadyRegistered();
    error NotRegistered();
    error InvalidAddress();
    error InvalidAmount();
    error InsufficientBalance();
    error TransferFailed();
    error AmplopNotFound();
    error AmplopExpired();
    error AmplopNotExpired();
    error NotCreator();
    error InsufficientAllowance();

    // ============================================================
    // CONSTRUCTOR
    // ============================================================

    constructor(address _usdcAddress) Ownable(msg.sender) {
        if (_usdcAddress == address(0)) revert InvalidAddress();
        usdcToken = IERC20(_usdcAddress);
    }

    // ============================================================
    // VIEW FUNCTIONS
    // ============================================================

    /// @notice Check if phone hash is registered
    function isRegistered(bytes32 phoneHash) external view returns (bool) {
        return phoneToAccount[phoneHash] != address(0);
    }

    /// @notice Get account from phone hash
    function getAccount(bytes32 phoneHash) external view returns (address) {
        address account = phoneToAccount[phoneHash];
        if (account == address(0)) revert NotRegistered();
        return account;
    }

    /// @notice Get amplop remaining info
    function getAmplopRemaining(bytes32 amplopId) external view returns (uint256 remaining) {
        if (!amplopExists[amplopId]) revert AmplopNotFound();
        remaining = amplopTotalAmounts[amplopId] - amplopClaimedAmounts[amplopId];
    }

    /// @notice Get contract ETH balance (for registration bonus funding)
    function getContractETHBalance() external view returns (uint256) {
        return address(this).balance;
    }

    // ============================================================
    // REGISTRATION
    // ============================================================

    /// @notice Register phone hash with wallet address
    /// @dev Called by backend after phone verification
    /// @param phoneHash Hashed phone number
    /// @param walletAddress Generated wallet address
    function register(bytes32 phoneHash, address walletAddress) external nonReentrant {
        if (phoneToAccount[phoneHash] != address(0)) revert AlreadyRegistered();
        if (walletAddress == address(0)) revert InvalidAddress();

        phoneToAccount[phoneHash] = walletAddress;
        registrationTime[phoneHash] = block.timestamp;

        emit Registered(phoneHash, walletAddress, block.timestamp);

        // Send registration bonus if available
        if (address(this).balance >= REGISTRATION_BONUS) {
            (bool sent, ) = walletAddress.call{value: REGISTRATION_BONUS}("");
            if (sent) {
                emit RegistrationBonusSent(phoneHash, walletAddress, REGISTRATION_BONUS);
            }
        }
    }

    // ============================================================
    // TRANSFER FUNCTIONS
    // ============================================================

    /// @notice Transfer USDC using phone hash
    /// @param receiverHash Phone hash of recipient
    /// @param amount Amount to transfer (6 decimals for USDC)
    function transferUSDC(bytes32 receiverHash, uint256 amount) external {
        address receiver = phoneToAccount[receiverHash];
        if (receiver == address(0)) revert NotRegistered();
        if (amount == 0) revert InvalidAmount();

        _transferFromSender(msg.sender, receiver, amount);
        emit Transferred(receiverHash, msg.sender, receiver, amount);
    }

    /// @notice Transfer USDC directly to address
    function transferUSDCDirect(address receiver, uint256 amount) external {
        if (receiver == address(0)) revert InvalidAddress();
        if (amount == 0) revert InvalidAmount();

        _transferFromSender(msg.sender, receiver, amount);
        emit Transferred(bytes32(0), msg.sender, receiver, amount);
    }

    /// @notice Batch transfer to multiple phone hashes
    function batchTransfer(bytes32[] calldata receiverHashes, uint256[] calldata amounts) external nonReentrant {
        if (receiverHashes.length != amounts.length) revert InvalidAmount();
        if (receiverHashes.length == 0 || receiverHashes.length > 100) revert InvalidAmount();

        uint256 totalAmount = 0;

        // Validate all receivers first
        for (uint256 i = 0; i < receiverHashes.length; i++) {
            address receiver = phoneToAccount[receiverHashes[i]];
            if (receiver == address(0)) revert NotRegistered();
            if (amounts[i] == 0) revert InvalidAmount();
            totalAmount += amounts[i];
        }

        // Check allowance once
        if (usdcToken.allowance(msg.sender, address(this)) < totalAmount) {
            revert InsufficientAllowance();
        }

        // Execute transfers
        for (uint256 i = 0; i < receiverHashes.length; i++) {
            address receiver = phoneToAccount[receiverHashes[i]];
            _transferFromSender(msg.sender, receiver, amounts[i]);
            emit Transferred(receiverHashes[i], msg.sender, receiver, amounts[i]);
        }
    }

    // ============================================================
    // AMPLOP (RED ENVELOPE) - SIMPLIFIED
    // ============================================================

    /// @notice Create Amplop - Lock funds in contract
    /// @dev Distribution logic, winner selection, and amounts calculated OFF-CHAIN
    /// @param amplopId Unique ID (generated off-chain: keccak256(creator, timestamp, random))
    /// @param maxWinners Maximum number of winners (for frontend calculation)
    /// @param totalAmount Total USDC amount to lock
    function createAmplop(
        bytes32 amplopId,
        uint256 maxWinners,
        uint256 totalAmount
    ) external nonReentrant {
        if (totalAmount == 0) revert InvalidAmount();
        if (maxWinners == 0) revert InvalidAmount();
        if (amplopExists[amplopId]) revert InvalidAddress(); // ID already exists

        // Transfer USDC from creator to contract
        if (usdcToken.allowance(msg.sender, address(this)) < totalAmount) {
            revert InsufficientAllowance();
        }

        if (!usdcToken.transferFrom(msg.sender, address(this), totalAmount)) {
            revert TransferFailed();
        }

        // Store minimal on-chain data
        amplopCreators[amplopId] = msg.sender;
        amplopTotalAmounts[amplopId] = totalAmount;
        amplopClaimedAmounts[amplopId] = 0;
        amplopExpiry[amplopId] = block.timestamp + AMPLOP_EXPIRY;
        amplopExists[amplopId] = true;

        emit AmplopCreated(amplopId, msg.sender, totalAmount, maxWinners, amplopExpiry[amplopId]);
    }

    /// @notice Claim Amplop - Withdraw pre-calculated amount
    /// @dev Claim amount determined OFF-CHAIN (random/equal distribution calculated in frontend)
    /// @param amplopId Amplop ID
    /// @param amount Amount to claim (pre-calculated off-chain and validated on-chain)
    function claimAmplop(bytes32 amplopId, uint256 amount) external nonReentrant {
        if (!amplopExists[amplopId]) revert AmplopNotFound();
        if (block.timestamp > amplopExpiry[amplopId]) revert AmplopExpired();
        if (amount == 0) revert InvalidAmount();

        // Check sufficient remaining balance
        uint256 remaining = amplopTotalAmounts[amplopId] - amplopClaimedAmounts[amplopId];
        if (amount > remaining) revert InsufficientBalance();

        // Update claimed amount
        amplopClaimedAmounts[amplopId] += amount;

        // Transfer to claimer
        if (!usdcToken.transfer(msg.sender, amount)) {
            revert TransferFailed();
        }

        emit AmplopClaimed(amplopId, msg.sender, amount);
    }

    /// @notice Refund expired Amplop - Creator reclaims unclaimed funds
    /// @param amplopId Amplop ID
    function refundAmplop(bytes32 amplopId) external nonReentrant {
        if (!amplopExists[amplopId]) revert AmplopNotFound();
        if (amplopCreators[amplopId] != msg.sender) revert NotCreator();
        if (block.timestamp <= amplopExpiry[amplopId]) revert AmplopNotExpired();

        uint256 remaining = amplopTotalAmounts[amplopId] - amplopClaimedAmounts[amplopId];

        // Delete amplop
        amplopExists[amplopId] = false;

        // Refund remaining amount
        if (remaining > 0) {
            if (!usdcToken.transfer(msg.sender, remaining)) {
                revert TransferFailed();
            }
        }

        emit AmplopRefunded(amplopId, msg.sender, remaining);
    }

    // ============================================================
    // WITHDRAW FUNCTIONS
    // ============================================================

    /// @notice Withdraw USDC with 1% fee to admin
    /// @param toAddress Destination address
    /// @param amount Amount to withdraw
    function withdraw(address toAddress, uint256 amount) external nonReentrant {
        if (toAddress == address(0)) revert InvalidAddress();
        if (amount == 0) revert InvalidAmount();

        uint256 fee = (amount * WITHDRAW_FEE_BPS) / 10000;
        uint256 amountAfterFee = amount - fee;

        if (!usdcToken.transferFrom(msg.sender, toAddress, amountAfterFee)) {
            revert TransferFailed();
        }

        if (fee > 0) {
            if (!usdcToken.transferFrom(msg.sender, owner(), fee)) {
                revert TransferFailed();
            }
        }

        emit Withdrawn(bytes32(0), msg.sender, amount, fee);
    }

    // ============================================================
    // ADMIN FUNCTIONS
    // ============================================================

    /// @notice Deposit ETH for registration bonuses
    function depositETH() external payable {
        if (msg.value == 0) revert InvalidAmount();
    }

    /// @notice Emergency withdraw USDC (owner only)
    function emergencyWithdraw(uint256 amount) external onlyOwner {
        if (!usdcToken.transfer(owner(), amount)) {
            revert TransferFailed();
        }
    }

    /// @notice Withdraw ETH (owner only)
    function withdrawETH(uint256 amount) external onlyOwner {
        if (amount == 0) revert InvalidAmount();
        if (address(this).balance < amount) revert InsufficientBalance();

        (bool sent, ) = owner().call{value: amount}("");
        if (!sent) revert TransferFailed();
    }

    // ============================================================
    // INTERNAL FUNCTIONS
    // ============================================================

    function _transferFromSender(address sender, address receiver, uint256 amount) internal {
        if (usdcToken.allowance(sender, address(this)) < amount) {
            revert InsufficientAllowance();
        }
        if (!usdcToken.transferFrom(sender, receiver, amount)) {
            revert TransferFailed();
        }
    }

    // ============================================================
    // RECEIVE
    // ============================================================

    receive() external payable {
        if (msg.value == 0) revert InvalidAmount();
    }

    fallback() external payable {
        if (msg.value == 0) revert InvalidAmount();
    }
}
