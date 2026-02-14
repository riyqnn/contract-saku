// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @title USDCStaking - Simple USDC Staking with Liquid Staking (stUSDC)
/// @notice Stake USDC tokens to earn rewards with liquid staking token support
contract USDCStaking is ERC20, ERC20Permit, Ownable, ReentrancyGuard {
    // ============================================================
    // STATE VARIABLES
    // ============================================================

    /// @notice The USDC token being staked
    IERC20 public immutable usdcToken;

    /// @notice Total USDC staked in contract
    uint256 public totalStaked;

    /// @notice Accumulated rewards per share (scaled by 1e18)
    uint256 public accRewardPerShare;

    /// @notice Last time rewards were updated
    uint256 public lastRewardTime;

    /// @notice Reward rate per second
    uint256 public rewardRate;

    /// @notice End timestamp of current reward period
    uint256 public rewardEndTime;

    // ============================================================
    // USER STAKING DATA
    // ============================================================

    /// @notice User reward debt
    mapping(address => uint256) public userRewardDebt;

    /// @notice User staked amount
    mapping(address => uint256) public userStakedAmount;

    // ============================================================
    // CONSTANTS
    // ============================================================

    uint256 public constant MIN_STAKE_AMOUNT = 1_000_000; // 1 USDC (6 decimals)

    // ============================================================
    // EVENTS
    // ============================================================

    event Staked(address indexed user, uint256 amount);
    event Unstaked(address indexed user, uint256 amount);
    event RewardsClaimed(address indexed user, uint256 amount);
    event RewardPoolAdded(uint256 amount, uint256 duration);

    // ============================================================
    // CUSTOM ERRORS
    // ============================================================

    error InsufficientStakeAmount();
    error NoStakedAmount();
    error NoRewardsToClaim();
    error InvalidAmount();

    // ============================================================
    // CONSTRUCTOR
    // ============================================================

    /// @notice Constructor to initialize staking contract
    /// @param _usdcToken Address of USDC token contract
    /// @param _initialRewardRate Initial reward rate per second (6 decimals)
    /// @param _rewardDuration Duration of reward distribution in seconds
    constructor(
        address _usdcToken,
        uint256 _initialRewardRate,
        uint256 _rewardDuration
    ) ERC20("Liquid Staked USDC", "stUSDC") ERC20Permit("Liquid Staked USDC") Ownable(msg.sender) {
        if (_usdcToken == address(0)) revert InvalidAmount();

        usdcToken = IERC20(_usdcToken);
        rewardRate = _initialRewardRate;
        rewardEndTime = block.timestamp + _rewardDuration;
        lastRewardTime = block.timestamp;
    }

    // ============================================================
    // VIEW FUNCTIONS
    // ============================================================

    /// @notice Get pending rewards for a user
    /// @param _user Address of user
    /// @return Pending rewards amount
    function getPendingRewards(address _user) external view returns (uint256) {
        uint256 _totalStaked = totalStaked;
        uint256 _accRewardPerShare = accRewardPerShare;

        if (block.timestamp > lastRewardTime && _totalStaked != 0) {
            uint256 timeDelta = _min(block.timestamp, rewardEndTime) - lastRewardTime;
            uint256 rewards = timeDelta * rewardRate;
            _accRewardPerShare += (rewards * 1e18) / _totalStaked;
        }

        uint256 userAmount = userStakedAmount[_user];
        return (userAmount * _accRewardPerShare) / 1e18 - userRewardDebt[_user];
    }

    /// @notice Get user staking info
    /// @param _user Address of user
    /// @return staked Amount staked
    /// @return share Percentage share (scaled by 100)
    function getUserInfo(address _user) external view returns (uint256 staked, uint256 share) {
        staked = userStakedAmount[_user];
        share = totalStaked > 0 ? (staked * 100) / totalStaked : 0;
    }

    // ============================================================
    // STAKING FUNCTIONS
    // ============================================================

    /// @notice Stake USDC tokens to receive stUSDC tokens
    /// @param _amount Amount of USDC to stake (6 decimals)
    function stake(uint256 _amount) external nonReentrant {
        _updateRewards();

        if (_amount < MIN_STAKE_AMOUNT) revert InsufficientStakeAmount();

        // Transfer USDC from user to contract
        if (!usdcToken.transferFrom(msg.sender, address(this), _amount)) {
            revert InvalidAmount();
        }

        // Update user stake
        uint256 userAmount = userStakedAmount[msg.sender];
        userStakedAmount[msg.sender] = userAmount + _amount;

        // Mint stUSDC tokens 1:1 ratio (liquid staking token)
        _mint(msg.sender, _amount);

        // Update reward debt
        userRewardDebt[msg.sender] += (_amount * accRewardPerShare) / 1e18;

        // Update total staked
        totalStaked += _amount;

        emit Staked(msg.sender, _amount);
    }

    /// @notice Unstake USDC tokens by burning stUSDC
    /// @param _amount Amount of stUSDC to burn
    function unstake(uint256 _amount) external nonReentrant {
        _updateRewards();

        uint256 userAmount = userStakedAmount[msg.sender];

        if (_amount == 0 || _amount > userAmount) revert InvalidAmount();
        if (userAmount == 0) revert NoStakedAmount();

        // Burn stUSDC tokens
        _burn(msg.sender, _amount);

        // Update user stake
        userStakedAmount[msg.sender] = userAmount - _amount;

        // Update reward debt
        uint256 rewardDebtReduction = (_amount * accRewardPerShare) / 1e18;
        userRewardDebt[msg.sender] -= rewardDebtReduction;

        // Update total staked
        totalStaked -= _amount;

        // Transfer USDC back to user
        if (!usdcToken.transfer(msg.sender, _amount)) {
            revert InvalidAmount();
        }

        emit Unstaked(msg.sender, _amount);
    }

    /// @notice Unstake all staked USDC tokens
    function unstakeAll() external nonReentrant {
        _updateRewards();

        uint256 amount = userStakedAmount[msg.sender];

        if (amount == 0) revert NoStakedAmount();

        // Burn all stUSDC tokens
        _burn(msg.sender, amount);

        // Reset user stake
        userStakedAmount[msg.sender] = 0;
        userRewardDebt[msg.sender] = 0;

        // Update total staked
        totalStaked -= amount;

        // Transfer USDC back to user
        if (!usdcToken.transfer(msg.sender, amount)) {
            revert InvalidAmount();
        }

        emit Unstaked(msg.sender, amount);
    }

    // ============================================================
    // REWARD FUNCTIONS
    // ============================================================

    /// @notice Claim accumulated rewards
    function claimRewards() external nonReentrant {
        _updateRewards();

        uint256 userAmount = userStakedAmount[msg.sender];
        uint256 pending = (userAmount * accRewardPerShare) / 1e18 - userRewardDebt[msg.sender];

        if (pending == 0) revert NoRewardsToClaim();

        userRewardDebt[msg.sender] = (userAmount * accRewardPerShare) / 1e18;

        // Transfer USDC as rewards
        if (!usdcToken.transfer(msg.sender, pending)) {
            revert InvalidAmount();
        }

        emit RewardsClaimed(msg.sender, pending);
    }

    /// @notice Claim rewards and restake them (auto-compound)
    function compoundRewards() external nonReentrant {
        _updateRewards();

        uint256 userAmount = userStakedAmount[msg.sender];
        uint256 pending = (userAmount * accRewardPerShare) / 1e18 - userRewardDebt[msg.sender];

        if (pending == 0) revert NoRewardsToClaim();

        // Update reward debt
        userRewardDebt[msg.sender] = (userAmount * accRewardPerShare) / 1e18;

        // Mint stUSDC for the compounded amount
        _mint(msg.sender, pending);

        // Update user stake
        userStakedAmount[msg.sender] = userAmount + pending;
        totalStaked += pending;

        // Update reward debt for new stake
        userRewardDebt[msg.sender] += (pending * accRewardPerShare) / 1e18;

        emit Staked(msg.sender, pending);
        emit RewardsClaimed(msg.sender, pending);
    }

    // ============================================================
    // INTERNAL FUNCTIONS
    // ============================================================

    /// @notice Update reward variables
    function _updateRewards() internal {
        uint256 currentTime = block.timestamp;
        uint256 _totalStaked = totalStaked;

        if (currentTime > lastRewardTime) {
            if (_totalStaked != 0) {
                uint256 timeDelta = _min(currentTime, rewardEndTime) - lastRewardTime;
                uint256 rewards = timeDelta * rewardRate;
                accRewardPerShare += (rewards * 1e18) / _totalStaked;
            }
            lastRewardTime = currentTime;
        }
    }

    function _min(uint256 a, uint256 b) internal pure returns (uint256) {
        return a < b ? a : b;
    }

    // ============================================================
    // ADMIN FUNCTIONS
    // ============================================================

    /// @notice Add rewards to pool
    /// @param _amount Amount of reward tokens to add (6 decimals)
    /// @param _duration Duration of reward distribution
    function addRewardPool(uint256 _amount, uint256 _duration) external onlyOwner {
        if (_amount == 0 || _duration == 0) revert InvalidAmount();

        _updateRewards();

        if (!usdcToken.transferFrom(msg.sender, address(this), _amount)) {
            revert InvalidAmount();
        }

        rewardRate = _amount / _duration;
        rewardEndTime = block.timestamp + _duration;
        lastRewardTime = block.timestamp;

        emit RewardPoolAdded(_amount, _duration);
    }

    /// @notice Recover accidentally sent tokens (except staked USDC)
    /// @param _token Address of token to recover
    /// @param _amount Amount to recover
    function recoverTokens(address _token, uint256 _amount) external onlyOwner {
        if (_token == address(usdcToken)) revert InvalidAmount();
        if (!IERC20(_token).transfer(owner(), _amount)) {
            revert InvalidAmount();
        }
    }
}
