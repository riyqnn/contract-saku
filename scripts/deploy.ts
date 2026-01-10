import { ethers } from "hardhat";

async function main() {
  // 1. Ambil wallet deployer (akun kamu yang ada di .env)
  const [deployer] = await ethers.getSigners();
  console.log("Deploying contracts with the account:", deployer.address);

  // --- KONFIGURASI ALAMAT (BASE SEPOLIA) ---
  // A. Dev Wallet 
  // Kita set ke alamat kamu sendiri dulu biar gampang
  const devWallet = deployer.address;

  // B. Signer Wallet
  // Ini wallet yang nanti dipakai backend buat tanda tangan. 
  // Untuk testing sekarang, pakai wallet kamu sendiri juga tidak apa-apa.
  const signerWallet = deployer.address; 

  console.log("----------------------------------------------------");
  console.log("Dev Wallet:", devWallet);
  console.log("Signer Wallet:", signerWallet);
  console.log("----------------------------------------------------");

  // 2. Deploy Contract
  // Perhatikan urutan argumen dalam array [ ] harus sama persis dengan constructor di Solidity
  const lockD = await ethers.deployContract("LockD", [
    devWallet,
    signerWallet
  ]);

  console.log("Menunggu konfirmasi blok...");
  await lockD.waitForDeployment();

  const contractAddress = await lockD.getAddress();

  console.log(`✅ LockD berhasil dideploy ke: ${contractAddress}`);
  
  console.log(`\nLangkah selanjutnya untuk Frontend:`);
  console.log(`1. Copy address ini ke config FE kamu: ${contractAddress}`);
  console.log(`2. Copy ABI dari artifacts/contracts/LockD.sol/LockD.json`);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});