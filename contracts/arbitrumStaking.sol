// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @title ArbitrumStaking - Simple ARB Staking with Liquid Staking (stARB)
/// @notice Stake ARB tokens to earn rewards with liquid staking token support
contract ArbitrumStaking is ERC20, ERC20Permit, Ownable, ReentrancyGuard {
    // ============================================================
    // STATE VARIABLES
    // ============================================================

    /// @notice The ARB token being staked
    IERC20 public immutable arbToken;

    /// @notice Total ARB staked in the contract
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

    uint256 public constant MIN_STAKE_AMOUNT = 0.01 ether;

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
    error RewardPeriodEnded();

    // ============================================================
    // CONSTRUCTOR
    // ============================================================

    /// @notice Constructor to initialize the staking contract
    /// @param _arbToken Address of the ARB token contract
    /// @param _initialRewardRate Initial reward rate per second
    /// @param _rewardDuration Duration of reward distribution in seconds
    constructor(
        address _arbToken,
        uint256 _initialRewardRate,
        uint256 _rewardDuration
    ) ERC20("Liquid Staked ARB", "stARB") ERC20Permit("Liquid Staked ARB") Ownable(msg.sender) {
        if (_arbToken == address(0)) revert InvalidAmount();

        arbToken = IERC20(_arbToken);
        rewardRate = _initialRewardRate;
        rewardEndTime = block.timestamp + _rewardDuration;
        lastRewardTime = block.timestamp;
    }

    // ============================================================
    // VIEW FUNCTIONS
    // ============================================================

    /// @notice Get pending rewards for a user
    /// @param _user Address of the user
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
    /// @param _user Address of the user
    /// @return staked Amount staked
    /// @return share Percentage share (scaled by 100)
    function getUserInfo(address _user) external view returns (uint256 staked, uint256 share) {
        staked = userStakedAmount[_user];
        share = totalStaked > 0 ? (staked * 100) / totalStaked : 0;
    }

    // ============================================================
    // STAKING FUNCTIONS
    // ============================================================

    /// @notice Stake ARB tokens to receive stARB tokens
    /// @param _amount Amount of ARB to stake
    function stake(uint256 _amount) external nonReentrant {
        _updateRewards();

        if (_amount < MIN_STAKE_AMOUNT) revert InsufficientStakeAmount();

        // Transfer ARB from user to contract
        if (!arbToken.transferFrom(msg.sender, address(this), _amount)) {
            revert InvalidAmount();
        }

        // Update user stake
        uint256 userAmount = userStakedAmount[msg.sender];
        userStakedAmount[msg.sender] = userAmount + _amount;

        // Mint stARB tokens 1:1 ratio (liquid staking token)
        _mint(msg.sender, _amount);

        // Update reward debt
        userRewardDebt[msg.sender] += (_amount * accRewardPerShare) / 1e18;

        // Update total staked
        totalStaked += _amount;

        emit Staked(msg.sender, _amount);
    }

    /// @notice Unstake ARB tokens by burning stARB
    /// @param _amount Amount of stARB to burn
    function unstake(uint256 _amount) external nonReentrant {
        _updateRewards();

        uint256 userAmount = userStakedAmount[msg.sender];

        if (_amount == 0 || _amount > userAmount) revert InvalidAmount();
        if (userAmount == 0) revert NoStakedAmount();

        // Burn stARB tokens
        _burn(msg.sender, _amount);

        // Update user stake
        userStakedAmount[msg.sender] = userAmount - _amount;

        // Update reward debt
        uint256 rewardDebtReduction = (_amount * accRewardPerShare) / 1e18;
        userRewardDebt[msg.sender] -= rewardDebtReduction;

        // Update total staked
        totalStaked -= _amount;

        // Transfer ARB back to user
        if (!arbToken.transfer(msg.sender, _amount)) {
            revert InvalidAmount();
        }

        emit Unstaked(msg.sender, _amount);
    }

    /// @notice Unstake all staked ARB tokens
    function unstakeAll() external nonReentrant {
        _updateRewards();

        uint256 amount = userStakedAmount[msg.sender];

        if (amount == 0) revert NoStakedAmount();

        // Burn all stARB tokens
        _burn(msg.sender, amount);

        // Reset user stake
        userStakedAmount[msg.sender] = 0;
        userRewardDebt[msg.sender] = 0;

        // Update total staked
        totalStaked -= amount;

        // Transfer ARB back to user
        if (!arbToken.transfer(msg.sender, amount)) {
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

        // Transfer ARB as rewards
        if (!arbToken.transfer(msg.sender, pending)) {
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

        // Mint stARB for the compounded amount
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

    /// @notice Add rewards to the pool
    /// @param _amount Amount of reward tokens to add
    /// @param _duration Duration of the reward distribution
    function addRewardPool(uint256 _amount, uint256 _duration) external onlyOwner {
        if (_amount == 0 || _duration == 0) revert InvalidAmount();

        _updateRewards();

        if (!arbToken.transferFrom(msg.sender, address(this), _amount)) {
            revert InvalidAmount();
        }

        rewardRate = _amount / _duration;
        rewardEndTime = block.timestamp + _duration;
        lastRewardTime = block.timestamp;

        emit RewardPoolAdded(_amount, _duration);
    }

    /// @notice Recover accidentally sent tokens (except staked ARB)
    /// @param _token Address of the token to recover
    /// @param _amount Amount to recover
    function recoverTokens(address _token, uint256 _amount) external onlyOwner {
        if (_token == address(arbToken)) revert InvalidAmount();
        if (!IERC20(_token).transfer(owner(), _amount)) {
            revert InvalidAmount();
        }
    }
}
