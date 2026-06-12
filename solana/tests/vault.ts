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
const FEE_BPS = 300;

describe("player-vault", () => {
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

  function vaultPda(owner: PublicKey): PublicKey {
    return PublicKey.findProgramAddressSync(
      [Buffer.from("vault"), owner.toBuffer()],
      program.programId
    )[0];
  }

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

  function usernameOf(v: any): string {
    return Buffer.from(v.username).toString().replace(/\0+$/, "");
  }

  async function createVault(owner: Keypair, depositSol: number) {
    await program.methods
      .createVault(new BN(depositSol * LAMPORTS_PER_SOL))
      .accounts({
        owner: owner.publicKey,
        vault: vaultPda(owner.publicKey),
        systemProgram: SystemProgram.programId,
      })
      .signers([owner])
      .rpc();
  }

  it("create_vault deposits and stores the owner", async () => {
    await createVault(host, 3);
    const pda = vaultPda(host.publicKey);
    const v = await program.account.playerVault.fetch(pda);
    assert.ok(v.owner.equals(host.publicKey));
    assert.equal(v.wins, 0);
    assert.equal(usernameOf(v), "");
    const lamports = await conn.getBalance(pda);
    assert.isAtLeast(lamports, 3 * LAMPORTS_PER_SOL); // deposit + rent
  });

  it("deposit tops the vault up", async () => {
    const pda = vaultPda(host.publicKey);
    const before = await conn.getBalance(pda);
    await program.methods
      .deposit(new BN(LAMPORTS_PER_SOL))
      .accounts({
        owner: host.publicKey,
        vault: pda,
        systemProgram: SystemProgram.programId,
      })
      .signers([host])
      .rpc();
    assert.equal(await conn.getBalance(pda), before + LAMPORTS_PER_SOL);
  });

  it("withdraw returns lamports to the owner wallet", async () => {
    const pda = vaultPda(host.publicKey);
    const walletBefore = await conn.getBalance(host.publicKey);
    await program.methods
      .withdraw(new BN(LAMPORTS_PER_SOL))
      .accounts({ owner: host.publicKey, vault: pda })
      .signers([host])
      .rpc();
    const walletAfter = await conn.getBalance(host.publicKey);
    assert.isAtLeast(walletAfter - walletBefore, LAMPORTS_PER_SOL - 10_000); // minus tx fee
  });

  it("rejects withdrawing into rent", async () => {
    const pda = vaultPda(host.publicKey);
    const balance = await conn.getBalance(pda);
    try {
      await program.methods
        .withdraw(new BN(balance)) // everything incl. rent
        .accounts({ owner: host.publicKey, vault: pda })
        .signers([host])
        .rpc();
      assert.fail("should have thrown");
    } catch (e: any) {
      assert.include(e.toString(), "InsufficientVaultBalance");
    }
  });

  it("rejects a non-owner withdrawal", async () => {
    try {
      await program.methods
        .withdraw(new BN(1))
        .accounts({
          owner: challenger.publicKey,
          vault: vaultPda(host.publicKey), // someone else's vault
        })
        .signers([challenger])
        .rpc();
      assert.fail("should have thrown");
    } catch (e: any) {
      assert.include(e.toString(), "ConstraintSeeds");
    }
  });

  it("set_username stores a valid name and rejects bad ones", async () => {
    const pda = vaultPda(host.publicKey);
    await program.methods
      .setUsername("PENG_42")
      .accounts({ owner: host.publicKey, vault: pda })
      .signers([host])
      .rpc();
    const v = await program.account.playerVault.fetch(pda);
    assert.equal(usernameOf(v), "PENG_42");

    for (const bad of ["AB", "lowercase", "WAY_TOO_LONG_NAME_X"]) {
      try {
        await program.methods
          .setUsername(bad)
          .accounts({ owner: host.publicKey, vault: pda })
          .signers([host])
          .rpc();
        assert.fail(`should have rejected "${bad}"`);
      } catch (e: any) {
        assert.include(e.toString(), "BadUsername");
      }
    }
  });

  it("vault-funded match: create, join, settle into winner's vault", async () => {
    await createVault(challenger, 3);
    const hostVault = vaultPda(host.publicKey);
    const challVault = vaultPda(challenger.publicKey);
    const seed = new BN(101);
    const pda = matchPda(host.publicKey, seed);

    const hostVaultBefore = await conn.getBalance(hostVault);
    await program.methods
      .createMatchFromVault(seed, STAKE)
      .accounts({
        host: host.publicKey,
        vault: hostVault,
        authority: authority.publicKey,
        matchAccount: pda,
        systemProgram: SystemProgram.programId,
      })
      .signers([host])
      .rpc();
    assert.equal(
      await conn.getBalance(hostVault),
      hostVaultBefore - STAKE.toNumber()
    );
    let m = await program.account.match.fetch(pda);
    assert.equal(m.funded, 1); // Vault
    assert.equal(m.state, 0); // Open

    await program.methods
      .joinMatchFromVault()
      .accounts({
        challenger: challenger.publicKey,
        vault: challVault,
        matchAccount: pda,
      })
      .signers([challenger])
      .rpc();
    m = await program.account.match.fetch(pda);
    assert.equal(m.state, 1); // Locked

    // wallet-variant settle must refuse a vault-funded match
    try {
      await program.methods
        .settle(challenger.publicKey)
        .accounts({
          authority: authority.publicKey,
          matchAccount: pda,
          winnerAccount: challenger.publicKey,
        })
        .signers([authority])
        .rpc();
      assert.fail("should have thrown");
    } catch (e: any) {
      assert.include(e.toString(), "WrongFunding");
    }

    // premature timeout refund must refuse
    try {
      await program.methods
        .timeoutRefundVault()
        .accounts({
          matchAccount: pda,
          hostVault: hostVault,
          challengerVault: challVault,
        })
        .rpc();
      assert.fail("should have thrown");
    } catch (e: any) {
      assert.include(e.toString(), "TimeoutNotReached");
    }

    const winBefore = await conn.getBalance(challVault);
    const authBefore = await conn.getBalance(authority.publicKey);
    await program.methods
      .settleVault(challenger.publicKey)
      .accounts({
        authority: authority.publicKey,
        matchAccount: pda,
        winnerVault: challVault,
        loserVault: hostVault,
      })
      .signers([authority])
      .rpc();

    const pot = STAKE.toNumber() * 2;
    const fee = Math.floor((pot * FEE_BPS) / 10_000);
    assert.isAtLeast(await conn.getBalance(challVault), winBefore + pot - fee);
    assert.equal(await conn.getBalance(authority.publicKey), authBefore + fee);
    assert.isNull(await conn.getAccountInfo(pda)); // escrow drained/closed

    const winner = await program.account.playerVault.fetch(challVault);
    const loser = await program.account.playerVault.fetch(hostVault);
    assert.equal(winner.wins, 1);
    assert.equal(winner.losses, 0);
    assert.equal(loser.losses, 1);
  });

  it("cancel_vault returns the stake to the host's vault", async () => {
    const hostVault = vaultPda(host.publicKey);
    const seed = new BN(102);
    const pda = matchPda(host.publicKey, seed);
    await program.methods
      .createMatchFromVault(seed, STAKE)
      .accounts({
        host: host.publicKey,
        vault: hostVault,
        authority: authority.publicKey,
        matchAccount: pda,
        systemProgram: SystemProgram.programId,
      })
      .signers([host])
      .rpc();
    const before = await conn.getBalance(hostVault);
    await program.methods
      .cancelVault()
      .accounts({
        host: host.publicKey,
        vault: hostVault,
        matchAccount: pda,
      })
      .signers([host])
      .rpc();
    // stake + match rent land back in the vault
    assert.isAtLeast(await conn.getBalance(hostVault), before + STAKE.toNumber());
    assert.isNull(await conn.getAccountInfo(pda));
  });

  it("rejects overstaking the vault balance", async () => {
    const seed = new BN(103);
    try {
      await program.methods
        .createMatchFromVault(seed, new BN(100 * LAMPORTS_PER_SOL))
        .accounts({
          host: host.publicKey,
          vault: vaultPda(host.publicKey),
          authority: authority.publicKey,
          matchAccount: matchPda(host.publicKey, seed),
          systemProgram: SystemProgram.programId,
        })
        .signers([host])
        .rpc();
      assert.fail("should have thrown");
    } catch (e: any) {
      assert.include(e.toString(), "InsufficientVaultBalance");
    }
  });
});
