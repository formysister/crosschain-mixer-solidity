// This setup uses Hardhat Ignition to manage smart contract deployments.
// Learn more about it at https://hardhat.org/ignition

import { ethers } from "hardhat"
import { buildModule } from "@nomicfoundation/hardhat-ignition/modules";

const MixerDeployment = buildModule("MixerDeployment", (m) => {
    // get deployer account
    const deployer = m.getAccount(0);

    // deploy token contract
    const token = m.contract("ERC20Standard", ["ZKSnark", "ZKS"], { from: deployer });

    // deploy poseidon contract
    const poseidon = m.contract("Poseidon", [], { from: deployer });

    // deploy verifier contracts
    const verifier = m.contract("Groth16Verifier", [], { from: deployer });

    // deploy mixer contract
    const mixer = m.contract("CrossChainMixer", [token, verifier, poseidon], { from: deployer });

    console.log("✅ Contracts deployed by:", deployer);

    return { token, poseidon, verifier, mixer };
});

export default MixerDeployment;
