/**
 * Server-side settlement helper.
 *
 * Called by the headless Godot server after an authoritative match result:
 *   npx ts-node scripts/settle_match.ts <matchAccount> <winnerPubkey> <loserPubkey>
 *
 * The signer is ANCHOR_WALLET, which must be the same authority public key used
 * when the host created the escrow. By default the web bridge uses the dev
 * wallet in ~/.config/solana/id.json and the program takes a 1.5% fee.
 */
import * as anchor from "@coral-xyz/anchor";
import { Program } from "@coral-xyz/anchor";
import { PublicKey } from "@solana/web3.js";
import idl from "../target/idl/duelverse_escrow.json";

function explorer(sig: string): string {
  const cluster = process.env.ANCHOR_PROVIDER_URL?.includes("devnet")
    ? "?cluster=devnet"
    : "";
  return `https://explorer.solana.com/tx/${sig}${cluster}`;
}

function vaultPda(programId: PublicKey, owner: PublicKey): PublicKey {
  return PublicKey.findProgramAddressSync(
    [Buffer.from("vault"), owner.toBuffer()],
    programId
  )[0];
}

async function main() {
  const [matchArg, winnerArg, loserArg] = process.argv.slice(2);
  if (!matchArg || !winnerArg || !loserArg) {
    throw new Error(
      "usage: settle_match.ts <matchAccount> <winnerPubkey> <loserPubkey>"
    );
  }

  const provider = anchor.AnchorProvider.env();
  anchor.setProvider(provider);
  const program = new Program(idl as anchor.Idl, provider);

  const matchAccount = new PublicKey(matchArg);
  const winner = new PublicKey(winnerArg);
  const loser = new PublicKey(loserArg);
  const winnerVault = vaultPda(program.programId, winner);
  const loserVault = vaultPda(program.programId, loser);

  const sig = await program.methods
    .settleVault(winner)
    .accounts({
      authority: provider.wallet.publicKey,
      matchAccount,
      winnerVault,
      loserVault,
    })
    .rpc();

  console.log(`settle_vault: ${explorer(sig)}`);
  console.log("[settle-match] PASS");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
