import { ethers } from "hardhat";

async function main() {
  console.log("Starting deployment...");

  // 1. Tentukan Initial Supply
  // Contract kamu menggunakan 6 decimals.
  // Jika ingin mint 1.000.000 token: 1,000,000 * 10^6
  const amountToMint = "1000000"; 
  const decimals = 6;
  
  // Menggunakan parseUnits untuk menangani angka besar (BigInt) dengan benar
  const initialSupply = ethers.parseUnits(amountToMint, decimals);

  console.log(`Preparing to deploy TestIDRX with supply: ${amountToMint} (${initialSupply.toString()} wei)`);

  // 2. Ambil Contract Factory
  // Pastikan nama string "TestIDRX" sama persis dengan nama class contract kamu
  const TestIDRXFactory = await ethers.getContractFactory("TestIDRX");

  // 3. Deploy Contract
  // Masukkan argumen constructor (initialSupply) di sini
  const testIDRX = await TestIDRXFactory.deploy(initialSupply);

  console.log("Sending deployment transaction...");

  // 4. Tunggu sampai transaksi deployment selesai (mined)
  await testIDRX.waitForDeployment();

  // 5. Ambil alamat contract yang sudah terdeploy
  const deployedAddress = await testIDRX.getAddress();

  console.log("-----------------------------------------");
  console.log(`✅ TestIDRX successfully deployed to: ${deployedAddress}`);
  console.log("-----------------------------------------");
}

// Pattern standar untuk menjalankan fungsi async di Hardhat
main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});