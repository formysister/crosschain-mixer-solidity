import fs from 'fs';
import * as snarkjs from 'snarkjs';
import { type Groth16Proof } from 'snarkjs';
import { poseidon2, poseidon4 } from 'poseidon-lite';
import crypto from 'crypto';

export type NumericString = `${number}` | string;

export type EthereumProof = {
    proof: Groth16Proof;
    publicSignals: NumericString[];
    calldata: {
        a: string[] | bigint[];
        b: string[][] | bigint[][];
        c: string[] | bigint[];
        psInput: string[] | bigint[];
    };
};

export type SolanaProof =
    {
        proof: { pi_a: string[]; pi_b: string[][]; pi_c: string[] };
        publicSignals: bigint[];
    }

export type SolWithdrawalNoteObject = {
    secret: string,
    nullifier: string,
    proof: SolanaProof
}

export type EthereumWithdrawalNoteObject = {
    secret: string,
    nullifier: string,
    proof: EthereumProof
}

export default class ZkSnark {
    // BN254 scalar field prime
    private static readonly FIELD_PRIME = BigInt('21888242871839275222246405745257275088548364400416034343698204186575808495617');

    /**
     * Computes a commitment using Poseidon hash for the withdrawal circuit.
     * @param secret - The user's secret (bigint).
     * @param nullifier - The user's nullifier (bigint).
     * @param currency - The currency address (bigint).
     * @param amount - The amount (bigint).
     * @returns The commitment as a bigint.
     */
    static computeCommitment(secret: bigint, nullifier: bigint, amount: bigint, mode: number | bigint): bigint {
        const inputs = [secret, nullifier, amount, mode];
        return poseidon4(inputs);
    }

    /**
     * Computes a nullifier hash using Poseidon hash.
     * @param nullifier - The nullifier (bigint).
     * @returns The nullifier hash as a bigint.
     */
    static computeNullifierHash(nullifier: bigint): bigint {
        return poseidon2([nullifier, BigInt(0)]);
    }

    // === Random Generation ===

    /**
     * Generates cryptographically strong random secret and nullifier for zero-knowledge proofs.
     * @returns An object containing the secret and nullifier as bigints.
     */
    static generateSecretAndNullifier(): { secret: bigint; nullifier: bigint } {
        try {
            // Generate 32-byte random values (256 bits)
            const secretBytes = crypto.randomBytes(32);
            const nullifierBytes = crypto.randomBytes(32);

            // Convert to bigints and reduce modulo the BN254 scalar field prime
            const secret = BigInt('0x' + secretBytes.toString('hex')) % this.FIELD_PRIME;
            const nullifier = BigInt('0x' + nullifierBytes.toString('hex')) % this.FIELD_PRIME;

            return { secret, nullifier };
        } catch (error) {
            throw new Error(`Failed to generate random secret and nullifier: ${(error as Error).message}`);
        }
    }

    /**
     * Generates a withdrawal proof using Groth16.
     * @param secret - The user's secret (bigint).
     * @param nullifier - The nullifier (bigint).
     * @param nullifierHash - The nullifier hash (bigint).
     * @param recipient - The recipient address (string).
     * @param currency - The currency address (string).
     * @param amount - The amount (bigint).
     * @returns An object containing the proof, public signals, and calldata.
     */
    static async createWithdrawalProof(
        secret: bigint,
        nullifier: bigint,
        amount: bigint,
        commitment: bigint,
        mode: number,
        root: bigint,
        pathElements: bigint[],
        pathIndices: number[]
    ): Promise<EthereumProof> {
        try {
            const wasmPath = "./zksnark/proof.wasm";
            const zkeyPath = "./zksnark/proof_final.zkey";

            const input = {
                secret: secret.toString(),
                nullifier: nullifier.toString(),
                amount: amount.toString(),
                commitment: commitment.toString(),
                mode: mode.toString(),
                root,
                pathElements,
                pathIndices
            };

            const { proof, publicSignals } = await snarkjs.groth16.fullProve(
                input,
                wasmPath,
                zkeyPath
            );

            const calldataStr = await snarkjs.groth16.exportSolidityCallData(proof, publicSignals);
            const argv: [
                string[],
                string[][],
                string[],
                string[]
            ] = JSON.parse("[" + calldataStr + "]");

            const a = argv[0];
            const b = argv[1];
            const c = argv[2];
            const psInput = argv[3];

            return { proof, publicSignals, calldata: { a, b, c, psInput } };
        } catch (error) {
            throw error;
        }
    }

    /**
     * Verifies a zero-knowledge proof off-chain for the withdrawal circuit.
     * @param zkData - An object containing the proof and public signals.
     * @returns True if the proof is valid, false otherwise.
     */
    static async offchainVerify(zkData: { proof: Groth16Proof; publicSignals: string[] }): Promise<boolean> {
        try {
            const { proof, publicSignals } = zkData;
            const vKey = JSON.parse(fs.readFileSync("./zksnark/proof_verification_key.json").toString());
            // const valid = await snarkjs.groth16.verify(vKey, publicSignals.map(s => s.toString()), proof);
            const valid = await snarkjs.groth16.verify(vKey, publicSignals, proof);
            return valid;
        } catch (error) {
            console.error("Error during verification:", error);
            return false;
        }
    }
}