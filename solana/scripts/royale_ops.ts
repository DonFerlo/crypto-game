/**
 * Server-side royale chain ops, one subcommand per call. The signer is
 * ANCHOR_WALLET (the game-server authority keypair).
 *
 *   npx ts-node scripts/royale_ops.ts create <seed> <entryFeeSol> <maxPlayers> <split>
 *       split: "80/20" | "70/20/10"          -> prints "royale: <pda>"
 *   npx ts-node scripts/royale_ops.ts status <royalePda>
 *       -> prints "players: <n> <pk1> <pk2> ..."
 *   npx ts-node scripts/royale_ops.ts lock <royalePda>
 *   npx ts-node scripts/royale_ops.ts settle <royalePda> <pk1st> [pk2nd] [pk3rd]
 *   npx ts-node scripts/royale_ops.ts cancel <royalePda>
 *
 * Every success path ends with "[royale-ops] PASS" so the Godot server can
 * grep the result.
 */
import * as anchor from "@coral-xyz/anchor";
import { BN, Program } from "@coral-xyz/anchor";
import { LAMPORTS_PER_SOL, PublicKey } from "@solana/web3.js";
import idl from "../target/idl/duelverse_escrow.json";

function explorer(sig: string): string {
  const cluster = process.env.ANCHOR_PROVIDER_URL?.includes("devnet")
    ? "?cluster=devnet"
    : "";
  return `https://explorer.solana.com/tx/${sig}${cluster}`;
}

function parseSplit(s: string): [number, number, number] {
  const parts = s.split("/").map((p) => parseInt(p, 10) * 100);
  while (parts.length < 3) parts.push(0);
  if (parts.reduce((a, b) => a + b, 0) !== 10_000) {
    throw new Error(`split ${s} does not sum to 100`);
  }
  return [parts[0], parts[1], parts[2]];
}

async function main() {
  const [cmd, ...args] = process.argv.slice(2);
  const provider = anchor.AnchorProvider.env();
  anchor.setProvider(provider);
  const program = new Program(idl as anchor.Idl, provider);
  const authority = provider.wallet.publicKey;

  if (cmd === "create") {
    const [seedArg, feeArg, maxArg, splitArg] = args;
    const seed = new BN(seedArg);
    const pda = PublicKey.findProgramAddressSync(
      [Buffer.from("royale"), authority.toBuffer(), seed.toArrayLike(Buffer, "le", 8)],
      program.programId
    )[0];
    const sig = await program.methods
      .createRoyale(
        seed,
        new BN(Math.round(parseFloat(feeArg) * LAMPORTS_PER_SOL)),
        parseInt(maxArg, 10),
        parseSplit(splitArg)
      )
      .accounts({ authority, royale: pda })
      .rpc();
    console.log(`create_royale: ${explorer(sig)}`);
    console.log(`royale: ${pda.toBase58()}`);
  } else if (cmd === "status") {
    const royale = new PublicKey(args[0]);
    const acct: any = await (program.account as any).royaleMatch.fetch(royale);
    const entered = acct.players
      .slice(0, acct.playerCount)
      .map((p: PublicKey) => p.toBase58());
    console.log(`players: ${acct.playerCount} ${entered.join(" ")}`);
  } else if (cmd === "lock") {
    const royale = new PublicKey(args[0]);
    const sig = await program.methods
      .lockRoyale()
      .accounts({ authority, royale })
      .rpc();
    console.log(`lock_royale: ${explorer(sig)}`);
  } else if (cmd === "settle") {
    const royale = new PublicKey(args[0]);
    const placements = args.slice(1).map((a) => new PublicKey(a));
    const sig = await program.methods
      .settleRoyale(placements)
      .accounts({ authority, royale })
      .remainingAccounts(
        placements.map((p) => ({ pubkey: p, isWritable: true, isSigner: false }))
      )
      .rpc();
    console.log(`settle_royale: ${explorer(sig)}`);
  } else if (cmd === "cancel") {
    const royale = new PublicKey(args[0]);
    const acct: any = await (program.account as any).royaleMatch.fetch(royale);
    const entrants = acct.players.slice(0, acct.playerCount);
    const sig = await program.methods
      .cancelRoyale()
      .accounts({ authority, royale })
      .remainingAccounts(
        entrants.map((p: PublicKey) => ({
          pubkey: p,
          isWritable: true,
          isSigner: false,
        }))
      )
      .rpc();
    console.log(`cancel_royale: ${explorer(sig)}`);
  } else {
    throw new Error(`unknown command: ${cmd}`);
  }
  console.log("[royale-ops] PASS");
}

main().catch((e) => {
  console.error("[royale-ops] FAIL:", e.message ?? e);
  process.exit(1);
});
