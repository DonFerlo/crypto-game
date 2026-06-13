/**
 * Devnet end-to-end demo: funds two throwaway players from the main wallet,
 * runs create_match -> join_match -> settle, and prints explorer links.
 *
 * Prereqs: program deployed to devnet (`anchor deploy --provider.cluster devnet`),
 * main wallet (~/.config/solana/id.json) holding ~0.5 devnet SOL.
 *
 * Run: ANCHOR_PROVIDER_URL=https://api.devnet.solana.com \
 *      ANCHOR_WALLET=$HOME/.config/solana/id.json \
 *      npx ts-node scripts/devnet_demo.ts
 */
import * as anchor from "@coral-xyz/anchor";
import { BN, Program } from "@coral-xyz/anchor";
import {
  Keypair,
  LAMPORTS_PER_SOL,
  PublicKey,
  SystemProgram,
  Transaction,
} from "@solana/web3.js";
import idl from "../target/idl/duelverse_escrow.json";

const STAKE = new BN(0.01 * LAMPORTS_PER_SOL);
const FUND = 0.05 * LAMPORTS_PER_SOL;

function explorer(sig: string): string {
  return `https://explorer.solana.com/tx/${sig}?cluster=devnet`;
}

async function main() {
  const provider = anchor.AnchorProvider.env();
  anchor.setProvider(provider);
  const program = new Program(idl as anchor.Idl, provider);
  const conn = provider.connection;
  const serverAuthority = provider.wallet; // main wallet plays the game server

  const host = Keypair.generate();
  const challenger = Keypair.generate();
  console.log("host:      ", host.publicKey.toBase58());
  console.log("challenger:", challenger.publicKey.toBase58());

  // fund both players from the main wallet
  const fundTx = new Transaction();
  for (const kp of [host, challenger]) {
    fundTx.add(
      SystemProgram.transfer({
        fromPubkey: serverAuthority.publicKey,
        toPubkey: kp.publicKey,
        lamports: FUND,
      })
    );
  }
  await provider.sendAndConfirm(fundTx);
  console.log("players funded with 0.05 SOL each");

  const seed = new BN(Date.now());
  const [pda] = PublicKey.findProgramAddressSync(
    [
      Buffer.from("match"),
      host.publicKey.toBuffer(),
      seed.toArrayLike(Buffer, "le", 8),
    ],
    program.programId
  );

  let sig = await program.methods
    .createMatch(seed, STAKE)
    .accounts({
      host: host.publicKey,
      authority: serverAuthority.publicKey,
      matchAccount: pda,
      systemProgram: SystemProgram.programId,
    })
    .signers([host])
    .rpc();
  console.log("create_match:", explorer(sig));

  sig = await program.methods
    .joinMatch()
    .accounts({
      challenger: challenger.publicKey,
      matchAccount: pda,
      systemProgram: SystemProgram.programId,
    })
    .signers([challenger])
    .rpc();
  console.log("join_match:  ", explorer(sig));

  // pretend the host won the duel
  sig = await program.methods
    .settle(host.publicKey)
    .accounts({
      authority: serverAuthority.publicKey,
      matchAccount: pda,
      winnerAccount: host.publicKey,
    })
    .rpc();
  console.log("settle:      ", explorer(sig));

  const hostBal = await conn.getBalance(host.publicKey);
  console.log(
    `host ends with ${hostBal / LAMPORTS_PER_SOL} SOL ` +
      `(staked 0.01, won pot 0.02 minus 1.5% fee)`
  );
  console.log("[devnet-demo] PASS");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
