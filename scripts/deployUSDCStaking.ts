import { ethers } from "hardhat";

/**
 * Deploy USDC Staking Contract on Arbitrum Sepolia
 *
 * Features:
 * - Stake USDC → Get stUSDC (Liquid Staking Token)
 * - Unstake stUSDC → Get USDC back
 * - Claim USDC rewards
 * - Auto-compound rewards
 */
async function main() {
  // USDC on Arbitrum Sepolia testnet
  const USDC_ADDRESS = "0x4aA676740f4b28925Dc9b11cD4642b2AEa57c424";

  // Reward configuration: 0.000001 USDC per second (6 decimals)
  // This equals ~0.0864 USDC per day
  const REWARD_PER_SECOND = BigInt(1_000_000); // 1 USDC (6 decimals) per day = ~0.00001157 per second
  const REWARD_DURATION = 30 * 24 * 60 * 60; // 30 days

  console.log("Starting deployment for USDCStaking...");
  console.log(`Network: Arbitrum Sepolia Testnet`);
  console.log(`USDC Token: ${USDC_ADDRESS}`);

  const [deployer] = await ethers.getSigners();
  console.log(`Deploying with account: ${deployer.address}`);

  // Get contract factory
  const USDCStakingFactory = await ethers.getContractFactory("USDCStaking");

  // Deploy contract
  const staking = await USDCStakingFactory.deploy(
    USDC_ADDRESS,
    REWARD_PER_SECOND,
    REWARD_DURATION
  );

  await staking.waitForDeployment();
  const stakingAddress = await staking.getAddress();

  console.log("-----------------------------------------");
  console.log(`✅ USDCStaking deployed!`);
  console.log(`📝 Address: ${stakingAddress}`);
  console.log(`🔗 USDC Token: ${USDC_ADDRESS}`);
  console.log(`-----------------------------------------`);

  console.log("\n📊 Contract Features:");
  console.log(`   • Stake USDC → Receive stUSDC (1:1 ratio)`);
  console.log(`   • Unstake stUSDC → Get USDC back`);
  console.log(`   • Earn USDC rewards`);
  console.log(`   • Auto-compound rewards`);
  console.log(`   • Minimum stake: 1 USDC`);

  console.log("\n📋 Add to .env:");
  console.log(`NEXT_PUBLIC_USDC_STAKING=${stakingAddress}`);
  console.log(`NEXT_PUBLIC_USDC_TOKEN=${USDC_ADDRESS}`);

  console.log("\n💡 Usage Examples:");
  console.log("\n1. Stake USDC:");
  console.log("   await usdc.approve(stakingAddress, amount)");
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
  const exampleReward = "1000000"; // 1 USDC in 6 decimals
  const exampleDuration = 30 * 24 * 60 * 60;
  console.log(`   await staking.addRewardPool(${exampleReward}, ${exampleDuration})`);

  console.log("\n🎉 Deployment completed!");
  console.log(`🔗 View on Arbiscan: https://sepolia.arbiscan.io/address/${stakingAddress}`);

  console.log("\n📝 Saved for verification:");
  console.log(`Contract: ${stakingAddress}`);
  console.log(`Constructor args: ${USDC_ADDRESS}, ${REWARD_PER_SECOND}, ${REWARD_DURATION}`);
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exitCode = 1;
  });
