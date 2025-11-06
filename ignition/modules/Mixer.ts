// This setup uses Hardhat Ignition to manage smart contract deployments.
// Learn more about it at https://hardhat.org/ignition

import { ethers } from "hardhat"
import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";
// import { poseidonContract } from "circomlibjs"

const MixerDeployment = buildModule("MixerDeployment", (m) => {
    // get deployer account
    const deployer = m.getAccount(0);

    // deploy token contract
    const token = m.contract("ERC20Standard", ["Aintivirus", "AINTI"], { from: deployer });

    // deploy poseidon contract
    const poseidon = m.contract("Poseidon", [], { from: deployer });

    // deploy verifier contracts
    const verifier = m.contract("Groth16Verifier", [], { from: deployer });

    // const token = "0x686c5961370db7f14f57f5a430e05deae64df504" // Mainnet

    // deploy mixer contract
    const mixer = m.contract("AintiVirusMixer", [token, verifier, poseidon], { from: deployer });

    console.log("✅ Contracts deployed by:", deployer);

    return { token, poseidon, verifier, mixer };
});

export default MixerDeployment;
