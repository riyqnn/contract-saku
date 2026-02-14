import { ethers } from "hardhat";

/**
 * Deploy Simplified ArbitrumStaking Contract
 *
 * Features:
 * - Stake ARB → Get stARB (Liquid Staking Token)
 * - Unstake stARB → Get ARB back
 * - Claim rewards
 * - Auto-compound rewards
 * - NO cooldown, NO emergency unstake, NO complex features
 */
async function main() {
  // ARB Token on Arbitrum Sepolia testnet
  const ARB_TOKEN_ADDRESS = "0x616E765c91312Ff9e0769C9C6d7898FfC9c357d9";

  // Reward configuration
  // Example: 1 ARB per day = 1e18 / 86400 ≈ 0.00000001157 ARB per second
  const REWARD_PER_SECOND = ethers.parseUnits("0.00000001157", 18);
  const REWARD_DURATION = 30 * 24 * 60 * 60; // 30 days

  console.log("Starting deployment for Simplified ArbitrumStaking...");
  console.log(`Network: Arbitrum Sepolia Testnet`);
  console.log(`ARB Token: ${ARB_TOKEN_ADDRESS}`);

  const [deployer] = await ethers.getSigners();
  console.log(`Deploying with account: ${deployer.address}`);

  // Get contract factory
  const ArbitrumStakingFactory = await ethers.getContractFactory("ArbitrumStaking");

  // Deploy contract
  // constructor(address _arbToken, uint256 _initialRewardRate, uint256 _rewardDuration)
  const staking = await ArbitrumStakingFactory.deploy(
    ARB_TOKEN_ADDRESS,
    REWARD_PER_SECOND,
    REWARD_DURATION
  );

  await staking.waitForDeployment();
  const stakingAddress = await staking.getAddress();

  console.log("-----------------------------------------");
  console.log(`✅ ArbitrumStaking deployed!`);
  console.log(`📝 Address: ${stakingAddress}`);
  console.log(`🔗 ARB Token: ${ARB_TOKEN_ADDRESS}`);
  console.log(`-----------------------------------------`);

  console.log("\n📊 Contract Features:");
  console.log(`   • Stake ARB → Receive stARB (1:1 ratio)`);
  console.log(`   • Unstake stARB → Get ARB back`);
  console.log(`   • Earn ARB rewards`);
  console.log(`   • Auto-compound rewards`);
  console.log(`   • Minimum stake: 0.01 ARB`);

  console.log("\n📋 Add to .env:");
  console.log(`NEXT_PUBLIC_ARBITRUM_STAKING=${stakingAddress}`);
  console.log(`NEXT_PUBLIC_ARB_TOKEN=${ARB_TOKEN_ADDRESS}`);

  console.log("\n💡 Usage Examples:");
  console.log("\n1. Stake ARB:");
  console.log("   await arb.approve(stakingAddress, amount)");
  console.log("   await staking.stake(amount)");

  console.log("\n2. Unstake:");
  console.log("   await staking.unstake(amount)");
  console.log("   // OR");
  console.log("   await staking.unstakeAll()");

  console.log("\n3. Claim Rewards:");
  console.log("   await staking.claimRewards()");

  console.log("\n4. Compound Rewards:");
  console.log("   await staking.compoundRewards()");

  console.log("\n5. Check Pending Rewards:");
  console.log("   const pending = await staking.getPendingRewards(address)");

  console.log("\n6. Add Reward Pool (owner):");
  const exampleReward = ethers.parseUnits("100", 18);
  const exampleDuration = 30 * 24 * 60 * 60;
  console.log(`   await staking.addRewardPool(${exampleReward}, ${exampleDuration})`);

  console.log("\n🎉 Deployment completed!");
  console.log(`🔗 View on Arbiscan: https://sepolia.arbiscan.io/address/${stakingAddress}`);
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exitCode = 1;
  });
