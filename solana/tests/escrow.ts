import * as anchor from "@coral-xyz/anchor";
import { Program, BN } from "@coral-xyz/anchor";
import {
  Keypair,
  LAMPORTS_PER_SOL,
  PublicKey,
  SystemProgram,
} from "@solana/web3.js";
import { assert } from "chai";
import { DuelverseEscrow } from "../target/types/duelverse_escrow";

const STAKE = new BN(LAMPORTS_PER_SOL); // 1 SOL
const FEE_BPS = 150;

describe("duelverse-escrow", () => {
  const provider = anchor.AnchorProvider.env();
  anchor.setProvider(provider);
  const program = anchor.workspace.DuelverseEscrow as Program<DuelverseEscrow>;
  const conn = provider.connection;

  const authority = Keypair.generate(); // the game server
  const host = Keypair.generate();
  const challenger = Keypair.generate();

  before(async () => {
    for (const kp of [authority, host, challenger]) {
      const sig = await conn.requestAirdrop(kp.publicKey, 10 * LAMPORTS_PER_SOL);
      await conn.confirmTransaction(sig);
    }
  });

  function matchPda(hostKey: PublicKey, seed: BN): PublicKey {
    return PublicKey.findProgramAddressSync(
      [
        Buffer.from("match"),
        hostKey.toBuffer(),
        seed.toArrayLike(Buffer, "le", 8),
      ],
      program.programId
    )[0];
  }

  async function createMatch(seed: BN): Promise<PublicKey> {
    const pda = matchPda(host.publicKey, seed);
    await program.methods
      .createMatch(seed, STAKE)
      .accounts({
        host: host.publicKey,
        authority: authority.publicKey,
        matchAccount: pda,
        systemProgram: SystemProgram.programId,
      })
      .signers([host])
      .rpc();
    return pda;
  }

  async function joinMatch(pda: PublicKey, who: Keypair) {
    await program.methods
      .joinMatch()
      .accounts({
        challenger: who.publicKey,
        matchAccount: pda,
        systemProgram: SystemProgram.programId,
      })
      .signers([who])
      .rpc();
  }

  it("happy path: create, join, settle pays winner minus fee", async () => {
    const pda = await createMatch(new BN(1));

    let m = await program.account.match.fetch(pda);
    assert.equal(m.state, 0); // Open
    assert.ok(m.stake.eq(STAKE));

    await joinMatch(pda, challenger);
    m = await program.account.match.fetch(pda);
    assert.equal(m.state, 1); // Locked
    assert.ok(m.challenger.equals(challenger.publicKey));

    const before = await conn.getBalance(challenger.publicKey);
    const authBefore = await conn.getBalance(authority.publicKey);

    await program.methods
      .settle(challenger.publicKey)
      .accounts({
        authority: authority.publicKey,
        matchAccount: pda,
        winnerAccount: challenger.publicKey,
      })
      .signers([authority])
      .rpc();

    const pot = STAKE.toNumber() * 2;
    const fee = Math.floor((pot * FEE_BPS) / 10_000);
    const after = await conn.getBalance(challenger.publicKey);
    const authAfter = await conn.getBalance(authority.publicKey);
    assert.isAtLeast(after - before, pot - fee); // winner got pot - fee (+ rent)
    assert.equal(authAfter - authBefore, fee); // server got the fee
    assert.isNull(await conn.getAccountInfo(pda)); // escrow closed
  });

  it("rejects settle from a non-authority", async () => {
    const pda = await createMatch(new BN(2));
    await joinMatch(pda, challenger);
    try {
      await program.methods
        .settle(challenger.publicKey)
        .accounts({
          authority: challenger.publicKey, // imposter
          matchAccount: pda,
          winnerAccount: challenger.publicKey,
        })
        .signers([challenger])
        .rpc();
      assert.fail("should have thrown");
    } catch (e: any) {
      assert.include(e.toString(), "WrongAuthority");
    }
  });

  it("rejects settling for a non-participant winner", async () => {
    const pda = matchPda(host.publicKey, new BN(2)); // still locked from prev test
    const outsider = Keypair.generate();
    try {
      await program.methods
        .settle(outsider.publicKey)
        .accounts({
          authority: authority.publicKey,
          matchAccount: pda,
          winnerAccount: outsider.publicKey,
        })
        .signers([authority])
        .rpc();
      assert.fail("should have thrown");
    } catch (e: any) {
      assert.include(e.toString(), "NotAParticipant");
    }
  });

  it("rejects joining your own match and double joins", async () => {
    const pda = await createMatch(new BN(3));
    try {
      await joinMatch(pda, host);
      assert.fail("self-join should fail");
    } catch (e: any) {
      assert.include(e.toString(), "SelfPlay");
    }
    await joinMatch(pda, challenger);
    const second = Keypair.generate();
    const sig = await conn.requestAirdrop(second.publicKey, 5 * LAMPORTS_PER_SOL);
    await conn.confirmTransaction(sig);
    try {
      await joinMatch(pda, second);
      assert.fail("double join should fail");
    } catch (e: any) {
      assert.include(e.toString(), "NotJoinable");
    }
  });

  it("host can cancel an unjoined match and is refunded", async () => {
    const pda = await createMatch(new BN(4));
    const before = await conn.getBalance(host.publicKey);
    await program.methods
      .cancel()
      .accounts({ host: host.publicKey, matchAccount: pda })
      .signers([host])
      .rpc();
    const after = await conn.getBalance(host.publicKey);
    assert.isAtLeast(after - before, STAKE.toNumber()); // stake + rent back
    assert.isNull(await conn.getAccountInfo(pda));
  });

  it("cannot cancel a locked match", async () => {
    const pda = await createMatch(new BN(5));
    await joinMatch(pda, challenger);
    try {
      await program.methods
        .cancel()
        .accounts({ host: host.publicKey, matchAccount: pda })
        .signers([host])
        .rpc();
      assert.fail("should have thrown");
    } catch (e: any) {
      assert.include(e.toString(), "NotCancellable");
    }
  });

  it("timeout refund is rejected before the deadline", async () => {
    const pda = matchPda(host.publicKey, new BN(5)); // locked just above
    try {
      await program.methods
        .timeoutRefund()
        .accounts({
          host: host.publicKey,
          challenger: challenger.publicKey,
          matchAccount: pda,
        })
        .rpc();
      assert.fail("should have thrown");
    } catch (e: any) {
      assert.include(e.toString(), "TimeoutNotReached");
    }
  });

  it("rejects a zero stake", async () => {
    const seed = new BN(6);
    const pda = matchPda(host.publicKey, seed);
    try {
      await program.methods
        .createMatch(seed, new BN(0))
        .accounts({
          host: host.publicKey,
          authority: authority.publicKey,
          matchAccount: pda,
          systemProgram: SystemProgram.programId,
        })
        .signers([host])
        .rpc();
      assert.fail("should have thrown");
    } catch (e: any) {
      assert.include(e.toString(), "ZeroStake");
    }
  });
});
