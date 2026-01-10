import { ethers } from "hardhat";

async function main() {
  const IDRX_ADDRESS = "0xf3BCF4755BA3FdF39936Ee73f6D828AEFF358AEd"; 

  console.log("Starting deployment for SakuRegistry...");
  console.log(`Using IDRX Token at address: ${IDRX_ADDRESS}`);

  // 1. Ambil Contract Factory
  const SakuRegistryFactory = await ethers.getContractFactory("SakuRegistry");

  // 2. Deploy Contract
  // Perhatikan: Kita memasukkan IDRX_ADDRESS ke dalam kurung deploy()
  // Ini karena constructor contract kamu meminta: constructor(address _idrxAddress)
  const sakuRegistry = await SakuRegistryFactory.deploy(IDRX_ADDRESS);

  console.log("Sending deployment transaction...");

  // 3. Tunggu sampai transaksi selesai
  await sakuRegistry.waitForDeployment();

  // 4. Ambil alamat contract SakuRegistry
  const registryAddress = await sakuRegistry.getAddress();

  console.log("-----------------------------------------");
  console.log(`✅ SakuRegistry successfully deployed to: ${registryAddress}`);
  console.log(`🔗 Linked to IDRX Token: ${IDRX_ADDRESS}`);
  console.log("-----------------------------------------");
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});