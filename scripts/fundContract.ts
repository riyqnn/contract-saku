import { ethers } from "hardhat";

async function main() {
  const CONTRACT_ADDRESS = "0x96E2CE19F730a902d0C87d75794E2c908Bd6B5aC";
  const FUNDING_AMOUNT = ethers.parseEther("0.005");

  const [deployer] = await ethers.getSigners();
  console.log(`Funding contract with account: ${deployer.address}`);
  console.log(`Contract address: ${CONTRACT_ADDRESS}`);
  console.log(`Amount: ${ethers.formatEther(FUNDING_AMOUNT)} BNB`);

  const tx = await deployer.sendTransaction({
    to: CONTRACT_ADDRESS,
    value: FUNDING_AMOUNT
  });

  console.log(`Transaction hash: ${tx.hash}`);
  await tx.wait();
  console.log("✅ Contract funded successfully!");

  const balance = await ethers.provider.getBalance(CONTRACT_ADDRESS);
  console.log(`💵 Contract BNB Balance: ${ethers.formatEther(balance)} BNB`);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
