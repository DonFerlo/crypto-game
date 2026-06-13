import * as anchor from "@coral-xyz/anchor";
import { Program, BN } from "@coral-xyz/anchor";
import { Keypair, LAMPORTS_PER_SOL, PublicKey } from "@solana/web3.js";
import { assert } from "chai";
import { DuelverseEscrow } from "../target/types/duelverse_escrow";

const ENTRY = new BN(LAMPORTS_PER_SOL / 10); // 0.1 SOL
const FEE_BPS = 150;
const SPLIT_70_20_10: [number, number, number] = [7000, 2000, 1000];
const SPLIT_80_20: [number, number, number] = [8000, 2000, 0];

describe("duelverse-royale", () => {
  const provider = anchor.AnchorProvider.env();
  anchor.setProvider(provider);
  const program = anchor.workspace.DuelverseEscrow as Program<DuelverseEscrow>;
  const conn = provider.connection;

  const authority = Keypair.generate(); // the game server
  const players = Array.from({ length: 4 }, () => Keypair.generate());

  before(async () => {
    for (const kp of [authority, ...players]) {
      const sig = await conn.requestAirdrop(kp.publicKey, 5 * LAMPORTS_PER_SOL);
      await conn.confirmTransaction(sig);
    }
  });

  function royalePda(seed: BN): PublicKey {
    return PublicKey.findProgramAddressSync(
      [
        Buffer.from("royale"),
        authority.publicKey.toBuffer(),
        seed.toArrayLike(Buffer, "le", 8),
      ],
      program.programId
    )[0];
  }

  async function createRoyale(
    seed: BN,
    split: [number, number, number] = SPLIT_70_20_10,
    maxPlayers = 8
  ): Promise<PublicKey> {
    const pda = royalePda(seed);
    await program.methods
      .createRoyale(seed, ENTRY, maxPlayers, split)
      .accounts({ authority: authority.publicKey, royale: pda })
      .signers([authority])
      .rpc();
    return pda;
  }

  async function enter(pda: PublicKey, player: Keypair): Promise<void> {
    await program.methods
      .enterRoyale()
      .accounts({ player: player.publicKey, royale: pda })
      .signers([player])
      .rpc();
  }

  it("runs a full pool: create, 4 enter, lock, settle 70/20/10", async () => {
    const pda = await createRoyale(new BN(1));
    for (const p of players) await enter(pda, p);

    const acct = await program.account.royaleMatch.fetch(pda);
    assert.equal(acct.playerCount, 4);

    await program.methods
      .lockRoyale()
      .accounts({ authority: authority.publicKey, royale: pda })
      .signers([authority])
      .rpc();

    const placements = [players[2], players[0], players[3]]; // 1st, 2nd, 3rd
    const before = await Promise.all(
      placements.map((p) => conn.getBalance(p.publicKey))
    );

    await program.methods
      .settleRoyale(placements.map((p) => p.publicKey))
      .accounts({ authority: authority.publicKey, royale: pda })
      .remainingAccounts(
        placements.map((p) => ({
          pubkey: p.publicKey,
          isWritable: true,
          isSigner: false,
        }))
      )
      .signers([authority])
      .rpc();

    const pot = ENTRY.toNumber() * 4;
    const payable = pot - Math.floor((pot * FEE_BPS) / 10_000);
    const after = await Promise.all(
      placements.map((p) => conn.getBalance(p.publicKey))
    );
    assert.equal(after[0] - before[0], Math.floor((payable * 7000) / 10_000));
    assert.equal(after[1] - before[1], Math.floor((payable * 2000) / 10_000));
    assert.equal(after[2] - before[2], Math.floor((payable * 1000) / 10_000));
    assert.equal(await conn.getBalance(pda), 0); // drained closed
  });

  it("80/20 split pays exactly two places", async () => {
    const pda = await createRoyale(new BN(2), SPLIT_80_20);
    await enter(pda, players[0]);
    await enter(pda, players[1]);
    await program.methods
      .lockRoyale()
      .accounts({ authority: authority.publicKey, royale: pda })
      .signers([authority])
      .rpc();
    const before = await conn.getBalance(players[1].publicKey);
    await program.methods
      .settleRoyale([players[1].publicKey, players[0].publicKey])
      .accounts({ authority: authority.publicKey, royale: pda })
      .remainingAccounts(
        [players[1], players[0]].map((p) => ({
          pubkey: p.publicKey,
          isWritable: true,
          isSigner: false,
        }))
      )
      .signers([authority])
      .rpc();
    const pot = ENTRY.toNumber() * 2;
    const payable = pot - Math.floor((pot * FEE_BPS) / 10_000);
    const after = await conn.getBalance(players[1].publicKey);
    assert.equal(after - before, Math.floor((payable * 8000) / 10_000));
  });

  it("rejects double-enter", async () => {
    const pda = await createRoyale(new BN(3));
    await enter(pda, players[0]);
    try {
      await enter(pda, players[0]);
      assert.fail("double enter should fail");
    } catch (e: any) {
      assert.include(e.toString(), "AlreadyEntered");
    }
  });

  it("rejects lock with fewer than 2 entrants", async () => {
    const pda = await createRoyale(new BN(4));
    await enter(pda, players[0]);
    try {
      await program.methods
        .lockRoyale()
        .accounts({ authority: authority.publicKey, royale: pda })
        .signers([authority])
        .rpc();
      assert.fail("lock with 1 entrant should fail");
    } catch (e: any) {
      assert.include(e.toString(), "NotEnoughPlayers");
    }
  });

  it("rejects settle from a non-authority", async () => {
    const pda = await createRoyale(new BN(5));
    await enter(pda, players[0]);
    await enter(pda, players[1]);
    await program.methods
      .lockRoyale()
      .accounts({ authority: authority.publicKey, royale: pda })
      .signers([authority])
      .rpc();
    try {
      await program.methods
        .settleRoyale([players[0].publicKey])
        .accounts({ authority: players[0].publicKey, royale: pda })
        .remainingAccounts([
          { pubkey: players[0].publicKey, isWritable: true, isSigner: false },
        ])
        .signers([players[0]])
        .rpc();
      assert.fail("non-authority settle should fail");
    } catch (e: any) {
      assert.include(e.toString(), "WrongAuthority");
    }
  });

  it("rejects a payout table that does not sum to 100%", async () => {
    try {
      await createRoyale(new BN(6), [5000, 2000, 1000]);
      assert.fail("bad payout table should fail");
    } catch (e: any) {
      assert.include(e.toString(), "BadPayoutTable");
    }
  });

  it("cancel refunds every entrant", async () => {
    const pda = await createRoyale(new BN(7));
    await enter(pda, players[0]);
    await enter(pda, players[1]);
    const before = await Promise.all(
      [players[0], players[1]].map((p) => conn.getBalance(p.publicKey))
    );
    await program.methods
      .cancelRoyale()
      .accounts({ authority: authority.publicKey, royale: pda })
      .remainingAccounts(
        [players[0], players[1]].map((p) => ({
          pubkey: p.publicKey,
          isWritable: true,
          isSigner: false,
        }))
      )
      .signers([authority])
      .rpc();
    const after = await Promise.all(
      [players[0], players[1]].map((p) => conn.getBalance(p.publicKey))
    );
    assert.equal(after[0] - before[0], ENTRY.toNumber());
    assert.equal(after[1] - before[1], ENTRY.toNumber());
    assert.equal(await conn.getBalance(pda), 0);
  });

  it("timeout refund is blocked before the deadline", async () => {
    const pda = await createRoyale(new BN(8));
    await enter(pda, players[0]);
    await enter(pda, players[1]);
    await program.methods
      .lockRoyale()
      .accounts({ authority: authority.publicKey, royale: pda })
      .signers([authority])
      .rpc();
    try {
      await program.methods
        .timeoutRefundRoyale()
        .accounts({
          cranker: players[0].publicKey,
          rentCollector: authority.publicKey,
          royale: pda,
        })
        .remainingAccounts(
          [players[0], players[1]].map((p) => ({
            pubkey: p.publicKey,
            isWritable: true,
            isSigner: false,
          }))
        )
        .signers([players[0]])
        .rpc();
      assert.fail("early timeout refund should fail");
    } catch (e: any) {
      assert.include(e.toString(), "TimeoutNotReached");
    }
  });
});
