import { HardhatUserConfig } from "hardhat/config";
import "@nomicfoundation/hardhat-toolbox";
import dotenv from "dotenv";

dotenv.config();
const config: HardhatUserConfig = {
    solidity: "0.8.28",
    networks: {
        mainnet: {
            url: "https://mainnet.infura.io/v3/{infura_api_key}",
            // url: "https://ethereum-rpc.publicnode.com",
            accounts: [process.env.PRIVKEY as string],
            gas: "auto",
            gasMultiplier: 1.2,
            gasPrice: 50_000_000_000,
            blockGasLimit: 0x1fffffffffffff
        },
        localnode: {
			url: "http://127.0.0.1:8545",
			accounts: [],
			blockGasLimit: 0x1fffffffffffff,
            forking: {
                url: "https://mainnet.infura.io/v3/{infura_api_key}",
                enabled: true
            },
            timeout: 1000000
		},
        hardhat: {
            forking: {
                url: "https://mainnet.infura.io/v3/{infura_api_key}",
                enabled: true,
            }
		}
    },
    etherscan: {
        apiKey: "{etherscan API key}" // Etherscan
    }
};

export default config;
