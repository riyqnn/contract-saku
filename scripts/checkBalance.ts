import { ethers } from "hardhat";

async function main() {
  const [signer] = await ethers.getSigners();
  const balance = await ethers.provider.getBalance(signer.address);

  console.log("Wallet:", signer.address);
  console.log("ETH Balance:", ethers.formatEther(balance), "ETH");

  // Check common testnet tokens
  const tokens = {
    "ARB (unofficial)": "0x616E765c91312Ff9e0769C9C6d7898FfC9c357d9",
    "USDC": "0x4aA676740f4b28925Dc9b11cD4642b2AEa57c424",
  };

  for (const [name, address] of Object.entries(tokens)) {
    try {
      const erc20 = new ethers.Contract(
        address,
        ["function balanceOf(address) view returns (uint256)", "function symbol() view returns (string)", "function decimals() view returns (uint8)", "function name() view returns (string)"],
        signer
      );
      const bal = await erc20.balanceOf(signer.address);
      const sym = await erc20.symbol();
      const dec = await erc20.decimals();
      const tokenName = await erc20.name();
      console.log(`${name} (${tokenName}, ${sym}):`, ethers.formatUnits(bal, dec));
    } catch (e: any) {
      console.log(`${name}: Error - ${(e.message || '').substring(0, 50)}`);
    }
  }

  console.log("\n🔗 Arbitrum Sepolia Faucets:");
  console.log("  ETH: https://sepolia-faucet.arbitrum.io/");
  console.log("  ARB: Use bridge from mainnet or check Discord");
}

main().catch(console.error);
