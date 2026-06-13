/**
 * Full royale chain cycle against the configured cluster (localnet/devnet):
 * create -> 3 generated players enter -> lock -> settle 70/20/10 -> verify
 * balances. Mirrors devnet_demo.ts for the duel escrow.
 *
 *   ANCHOR_PROVIDER_URL=http://127.0.0.1:8899 ANCHOR_WALLET=~/.config/solana/id.json \
 *     npx ts-node scripts/royale_demo.ts
 */
import * as anchor from "@coral-xyz/anchor";
import { BN, Program } from "@coral-xyz/anchor";
import { Keypair, LAMPORTS_PER_SOL, PublicKey, SystemProgram, Transaction } from "@solana/web3.js";
import idl from "../target/idl/duelverse_escrow.json";

const ENTRY_SOL = 0.05;
const FEE_BPS = 150;

async function main() {
  const provider = anchor.AnchorProvider.env();
  anchor.setProvider(provider);
  const program = new Program(idl as anchor.Idl, provider);
  const conn = provider.connection;
  const authority = provider.wallet.publicKey;

  // Fund three throwaway players from the authority wallet (works on both
  // localnet and devnet without airdrop rate limits).
  const players = Array.from({ length: 3 }, () => Keypair.generate());
  const fund = new Transaction();
  for (const p of players) {
    fund.add(SystemProgram.transfer({
      fromPubkey: authority,
      toPubkey: p.publicKey,
      lamports: Math.round(0.1 * LAMPORTS_PER_SOL),
    }));
  }
  await provider.sendAndConfirm(fund);
  console.log("funded 3 players");

  const seed = new BN(Date.now());
  const pda = PublicKey.findProgramAddressSync(
    [Buffer.from("royale"), authority.toBuffer(), seed.toArrayLike(Buffer, "le", 8)],
    program.programId
  )[0];
  await program.methods
    .createRoyale(seed, new BN(ENTRY_SOL * LAMPORTS_PER_SOL), 8,
      [7000, 2000, 1000])
    .accounts({ authority, royale: pda })
    .rpc();
  console.log(`created royale ${pda.toBase58()}`);

  for (const p of players) {
    await program.methods
      .enterRoyale()
      .accounts({ player: p.publicKey, royale: pda })
      .signers([p])
      .rpc();
  }
  console.log("3 players entered");

  await program.methods.lockRoyale().accounts({ authority, royale: pda }).rpc();
  console.log("locked");

  const placements = [players[1].publicKey, players[0].publicKey, players[2].publicKey];
  const before = await Promise.all(placements.map((p) => conn.getBalance(p)));
  await program.methods
    .settleRoyale(placements)
    .accounts({ authority, royale: pda })
    .remainingAccounts(
      placements.map((p) => ({ pubkey: p, isWritable: true, isSigner: false }))
    )
    .rpc();
  const after = await Promise.all(placements.map((p) => conn.getBalance(p)));

  const pot = ENTRY_SOL * LAMPORTS_PER_SOL * 3;
  const payable = pot - Math.floor((pot * FEE_BPS) / 10_000);
  const expect = [7000, 2000, 1000].map((b) => Math.floor((payable * b) / 10_000));
  for (let i = 0; i < 3; i++) {
    if (after[i] - before[i] !== expect[i]) {
      throw new Error(`place ${i + 1} payout mismatch: ${after[i] - before[i]} != ${expect[i]}`);
    }
  }
  console.log(`payouts verified: ${expect.map((l) => l / LAMPORTS_PER_SOL).join(" / ")} SOL`);
  console.log("[royale-demo] PASS");
}

main().catch((e) => {
  console.error("[royale-demo] FAIL:", e.message ?? e);
  process.exit(1);
});
