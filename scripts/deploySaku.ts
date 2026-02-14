import { ethers } from "hardhat";

/**
 * Deploy SakuRegistry - Simplified Version
 *
 * Removed Features (moved to off-chain):
 * - Complex amplop distribution logic (EQUAL/RANDOM calculations)
 * - QR payment escrow system
 * - Amplop metadata storage (senderName, message)
 * - Per-user claiming tracking
 *
 * On-chain only:
 * - Phone hash to address mapping
 * - USDC transfers
 * - Simple amplop (lock funds, claim, refund)
 * - Registration bonus
 */
async function main() {
  // Mock USDC on Arbitrum Sepolia testnet
  const USDC_ADDRESS = "0x4aA676740f4b28925Dc9b11cD4642b2AEa57c424";

  console.log("Starting deployment for Simplified SakuRegistry...");
  console.log(`Using USDC Token at address: ${USDC_ADDRESS}`);

  // Get deployer address (will be used as admin wallet)
  const [deployer] = await ethers.getSigners();
  console.log(`Deploying with account: ${deployer.address}`);
  console.log(`Admin/Owner wallet (for fees): ${deployer.address}`);

  // 1. Get Contract Factory
  const SakuRegistryFactory = await ethers.getContractFactory("SakuRegistry");

  // 2. Deploy Contract with USDC_ADDRESS
  // Simplified constructor: constructor(address _usdcAddress)
  const sakuRegistry = await SakuRegistryFactory.deploy(USDC_ADDRESS);

  console.log("Sending deployment transaction...");

  // 3. Wait for deployment
  await sakuRegistry.waitForDeployment();

  // 4. Get contract address
  const registryAddress = await sakuRegistry.getAddress();

  console.log("-----------------------------------------");
  console.log(`✅ SakuRegistry successfully deployed!`);
  console.log(`📝 Contract Address: ${registryAddress}`);
  console.log(`🔗 USDC Token: ${USDC_ADDRESS}`);
  console.log(`👛 Admin/Owner: ${deployer.address}`);
  console.log("-----------------------------------------");

  console.log("\n📊 Contract Features:");
  console.log(`   • Phone Hash Registration`);
  console.log(`   • USDC Transfers (single & batch)`);
  console.log(`   • Simplified Amplop (lock, claim, refund)`);
  console.log(`   • Registration Bonus: 0.001 ETH`);
  console.log(`   • Withdraw Fee: 1%`);
  console.log(`   • Amplop Expiry: 1 day`);

  // 5. Fund contract with ETH for registration bonus
  const fundingAmount = ethers.parseEther("0.01"); // Enough for ~10 registrations
  console.log(`\n💰 Funding contract with ${ethers.formatEther(fundingAmount)} ETH...`);

  const tx = await deployer.sendTransaction({
    to: registryAddress,
    value: fundingAmount
  });

  await tx.wait();

  console.log(`✅ Contract funded! Ready for ~10 new registrations.`);

  // Check balance
  const balance = await ethers.provider.getBalance(registryAddress);
  console.log(`💵 Contract ETH Balance: ${ethers.formatEther(balance)} ETH`);

  // 6. Environment variables for frontend
  console.log("\n📋 Add to your .env file:");
  console.log(`NEXT_PUBLIC_SAKU_REGISTRY_ADDRESS=${registryAddress}`);
  console.log(`NEXT_PUBLIC_USDC_TOKEN_ADDRESS=${USDC_ADDRESS}`);

  console.log("\n🔄 Off-chain to On-chain Architecture:");
  console.log("\n   OFF-CHAIN (Frontend + Database):");
  console.log("   • Amplop random distribution calculation");
  console.log("   • QR code generation");
  console.log("   • Amplop metadata (senderName, message)");
  console.log("   • Claim tracking per user");
  console.log("   • Winner selection logic");

  console.log("\n   ON-CHAIN (Smart Contract):");
  console.log("   • Phone hash → address mapping");
  console.log("   • USDC transfers");
  console.log("   • Amplop fund locking");
  console.log("   • Amplop claiming (pre-calculated amounts)");
  console.log("   • Amplop refund for expired");
  console.log("   • Registration bonus distribution");

  console.log("\n📝 Amplop Usage Example:");
  console.log("\n   1. FRONTEND: Create amplop with parameters");
  console.log("      - Generate unique amplopId");
  console.log("      - Calculate distribution (EQUAL/RANDOM)");
  console.log("      - Store metadata in DB");
  console.log("\n   2. CONTRACT: createAmplop(amplopId, maxWinners, totalAmount)");
  console.log("      - Locks USDC in contract");
  console.log("\n   3. FRONTEND: User claims amplop");
  console.log("      - Check DB if already claimed");
  console.log("      - Calculate claim amount (off-chain)");
  console.log("\n   4. CONTRACT: claimAmplop(amplopId, amount)");
  console.log("      - Validates and transfers USDC");
  console.log("\n   5. CONTRACT: refundAmplop(amplopId)");
  console.log("      - Creator can reclaim after expiry");

  console.log("\n🎉 Deployment completed!");
  console.log(`\n🔗 View on Arbiscan: https://sepolia.arbiscan.io/address/${registryAddress}`);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
