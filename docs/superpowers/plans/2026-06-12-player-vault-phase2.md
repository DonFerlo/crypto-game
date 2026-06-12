# Player Vault PDA (Phase 2) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Extend the `duelverse-escrow` Anchor program with per-player deposit vaults (deposit/withdraw/on-chain username/win-loss record) and a vault-funded match path, per the 2026-06-12 design spec.

**Architecture:** New `PlayerVault` PDA (`seeds = [b"vault", owner]`) holds player funds as raw lamports (spendable = lamports − rent-exempt minimum — no balance field to keep in sync). The existing `Match` account gains a `funded` discriminator (wallet vs vault). Vault-funded matches debit the vault directly (program-owned lamport moves); settlement credits the winner's vault and updates win/loss counters. Existing wallet-funded instructions stay unchanged in behavior.

**Tech Stack:** Anchor 0.31.1 (anchor-cli 1.0.2), Agave toolchain, TS tests via ts-mocha.

**Toolchain (from project memory — required for every build/test command):**
```bash
export PATH="$HOME/.local/share/solana/install/active_release/bin:$PATH"
cd solana
```
- `anchor test` is broken (wants surfpool). Instead: `solana-test-validator -r --gossip-port 8010` in background, `anchor build && anchor deploy`, then
  `ANCHOR_PROVIDER_URL=http://127.0.0.1:8899 ANCHOR_WALLET=~/.config/solana/id.json npx ts-mocha -p tsconfig.json -t 1000000 tests/<file>.ts`

---

### Task 1: Vault account + create/deposit/withdraw/set_username

**Files:**
- Modify: `solana/programs/duelverse-escrow/src/lib.rs`
- Test: `solana/tests/vault.ts` (created in Task 3)

- [ ] **Step 1: Add the `PlayerVault` account and constants**

After the `Match` impl block in `lib.rs`:

```rust
pub const USERNAME_LEN: usize = 16;
pub const USERNAME_MIN: usize = 3;

#[account]
pub struct PlayerVault {
    pub owner: Pubkey,
    pub username: [u8; USERNAME_LEN],
    pub wins: u32,
    pub losses: u32,
    pub bump: u8,
}

impl PlayerVault {
    pub const SPACE: usize = 8 + 32 + USERNAME_LEN + 4 + 4 + 1;
}
```

- [ ] **Step 2: Add the four vault instructions inside `#[program] pub mod duelverse_escrow`**

```rust
    /// Open a player's deposit vault, optionally funding it in the same tx.
    pub fn create_vault(ctx: Context<CreateVault>, deposit_lamports: u64) -> Result<()> {
        let v = &mut ctx.accounts.vault;
        v.owner = ctx.accounts.owner.key();
        v.username = [0u8; USERNAME_LEN];
        v.wins = 0;
        v.losses = 0;
        v.bump = ctx.bumps.vault;
        if deposit_lamports > 0 {
            system_program::transfer(
                CpiContext::new(
                    ctx.accounts.system_program.to_account_info(),
                    system_program::Transfer {
                        from: ctx.accounts.owner.to_account_info(),
                        to: ctx.accounts.vault.to_account_info(),
                    },
                ),
                deposit_lamports,
            )?;
        }
        Ok(())
    }

    /// Top up the vault from the owner's wallet.
    pub fn deposit(ctx: Context<Deposit>, lamports: u64) -> Result<()> {
        require!(lamports > 0, EscrowError::ZeroAmount);
        system_program::transfer(
            CpiContext::new(
                ctx.accounts.system_program.to_account_info(),
                system_program::Transfer {
                    from: ctx.accounts.owner.to_account_info(),
                    to: ctx.accounts.vault.to_account_info(),
                },
            ),
            lamports,
        )
    }

    /// Owner-only withdrawal back to the wallet; must leave rent in place.
    pub fn withdraw(ctx: Context<Withdraw>, lamports: u64) -> Result<()> {
        require!(lamports > 0, EscrowError::ZeroAmount);
        let vault_info = ctx.accounts.vault.to_account_info();
        let rent_min = Rent::get()?.minimum_balance(PlayerVault::SPACE);
        let spendable = vault_info.lamports().saturating_sub(rent_min);
        require!(lamports <= spendable, EscrowError::InsufficientVaultBalance);
        **vault_info.try_borrow_mut_lamports()? -= lamports;
        **ctx.accounts.owner.to_account_info().try_borrow_mut_lamports()? += lamports;
        Ok(())
    }

    /// Set/replace the on-chain display name: 3-16 chars of A-Z, 0-9, _.
    pub fn set_username(ctx: Context<SetUsername>, name: String) -> Result<()> {
        let bytes = name.as_bytes();
        require!(
            bytes.len() >= USERNAME_MIN && bytes.len() <= USERNAME_LEN,
            EscrowError::BadUsername
        );
        require!(
            bytes.iter().all(|c| c.is_ascii_uppercase() || c.is_ascii_digit() || *c == b'_'),
            EscrowError::BadUsername
        );
        let mut buf = [0u8; USERNAME_LEN];
        buf[..bytes.len()].copy_from_slice(bytes);
        ctx.accounts.vault.username = buf;
        Ok(())
    }
```

- [ ] **Step 3: Add the account contexts (after the existing `TimeoutRefund` struct)**

```rust
#[derive(Accounts)]
pub struct CreateVault<'info> {
    #[account(mut)]
    pub owner: Signer<'info>,
    #[account(
        init,
        payer = owner,
        space = PlayerVault::SPACE,
        seeds = [b"vault", owner.key().as_ref()],
        bump
    )]
    pub vault: Account<'info, PlayerVault>,
    pub system_program: Program<'info, System>,
}

#[derive(Accounts)]
pub struct Deposit<'info> {
    #[account(mut)]
    pub owner: Signer<'info>,
    #[account(mut, seeds = [b"vault", owner.key().as_ref()], bump = vault.bump)]
    pub vault: Account<'info, PlayerVault>,
    pub system_program: Program<'info, System>,
}

#[derive(Accounts)]
pub struct Withdraw<'info> {
    #[account(mut)]
    pub owner: Signer<'info>,
    #[account(mut, seeds = [b"vault", owner.key().as_ref()], bump = vault.bump)]
    pub vault: Account<'info, PlayerVault>,
}

#[derive(Accounts)]
pub struct SetUsername<'info> {
    pub owner: Signer<'info>,
    #[account(mut, seeds = [b"vault", owner.key().as_ref()], bump = vault.bump)]
    pub vault: Account<'info, PlayerVault>,
}
```

- [ ] **Step 4: Add new error variants to `EscrowError`**

```rust
    #[msg("amount must be > 0")]
    ZeroAmount,
    #[msg("vault balance too low (rent must stay)")]
    InsufficientVaultBalance,
    #[msg("username must be 3-16 chars of A-Z 0-9 _")]
    BadUsername,
    #[msg("match funding mode mismatch")]
    WrongFunding,
    #[msg("vault does not belong to that player")]
    WrongVault,
```

- [ ] **Step 5: Build**

```bash
export PATH="$HOME/.local/share/solana/install/active_release/bin:$PATH"
cd solana && anchor build
```
Expected: builds (mismatch warning is known-OK).

- [ ] **Step 6: Commit**

```bash
git add programs/duelverse-escrow/src/lib.rs
git commit -m "feat(solana): player vault — create/deposit/withdraw/username"
```

### Task 2: Vault-funded match path

**Files:**
- Modify: `solana/programs/duelverse-escrow/src/lib.rs`

- [ ] **Step 1: Add the funding discriminator to `Match`**

```rust
#[repr(u8)]
pub enum Funding {
    Wallet = 0,
    Vault = 1,
}
```

`Match` gains a field (after `seed`): `pub funded: u8,` and `Match::SPACE` becomes `8 + 32 * 3 + 8 + 1 + 8 + 8 + 8 + 1 + 1`.

In `create_match` add `m.funded = Funding::Wallet as u8;`. In `join_match`, `settle`, `cancel`, and `timeout_refund` add at the top of the existing state check:
`require!(m.funded == Funding::Wallet as u8, EscrowError::WrongFunding);`
(`cancel`'s check: refunding to the host wallet is only correct for wallet-funded matches.)

- [ ] **Step 2: Add vault-funded instructions**

```rust
    /// Host opens a match staked from their vault. The host wallet still
    /// signs (and pays the match account's rent + fees); the stake itself
    /// moves vault -> escrow without a wallet popup amount.
    pub fn create_match_from_vault(
        ctx: Context<CreateMatchFromVault>,
        seed: u64,
        stake: u64,
    ) -> Result<()> {
        require!(stake > 0, EscrowError::ZeroStake);
        let m = &mut ctx.accounts.match_account;
        m.host = ctx.accounts.host.key();
        m.challenger = Pubkey::default();
        m.authority = ctx.accounts.authority.key();
        m.stake = stake;
        m.state = MatchState::Open as u8;
        m.created_at = Clock::get()?.unix_timestamp;
        m.locked_at = 0;
        m.seed = seed;
        m.funded = Funding::Vault as u8;
        m.bump = ctx.bumps.match_account;
        move_from_vault(
            &ctx.accounts.vault.to_account_info(),
            &ctx.accounts.match_account.to_account_info(),
            stake,
        )
    }

    /// Challenger matches the stake from their vault; escrow locks.
    pub fn join_match_from_vault(ctx: Context<JoinMatchFromVault>) -> Result<()> {
        let m = &mut ctx.accounts.match_account;
        require!(m.funded == Funding::Vault as u8, EscrowError::WrongFunding);
        require!(m.state == MatchState::Open as u8, EscrowError::NotJoinable);
        require_keys_neq!(ctx.accounts.challenger.key(), m.host, EscrowError::SelfPlay);
        m.challenger = ctx.accounts.challenger.key();
        m.state = MatchState::Locked as u8;
        m.locked_at = Clock::get()?.unix_timestamp;
        let stake = m.stake;
        move_from_vault(
            &ctx.accounts.vault.to_account_info(),
            &ctx.accounts.match_account.to_account_info(),
            stake,
        )
    }

    /// Settle a vault-funded match: fee to authority, the rest into the
    /// winner's vault; win/loss counters update on both vaults.
    pub fn settle_vault(ctx: Context<SettleVault>, winner: Pubkey) -> Result<()> {
        let m = &ctx.accounts.match_account;
        require!(m.funded == Funding::Vault as u8, EscrowError::WrongFunding);
        require!(m.state == MatchState::Locked as u8, EscrowError::NotLocked);
        require!(
            winner == m.host || winner == m.challenger,
            EscrowError::NotAParticipant
        );
        let loser = if winner == m.host { m.challenger } else { m.host };
        require_keys_eq!(ctx.accounts.winner_vault.owner, winner, EscrowError::WrongVault);
        require_keys_eq!(ctx.accounts.loser_vault.owner, loser, EscrowError::WrongVault);
        let pot = m.stake.checked_mul(2).unwrap();
        let fee = pot.checked_mul(FEE_BPS).unwrap() / 10_000;
        ctx.accounts.match_account.state = MatchState::Settled as u8;
        ctx.accounts.winner_vault.wins += 1;
        ctx.accounts.loser_vault.losses += 1;
        let escrow_info = ctx.accounts.match_account.to_account_info();
        let total = escrow_info.lamports();
        **escrow_info.try_borrow_mut_lamports()? = 0;
        **ctx.accounts.authority.to_account_info().try_borrow_mut_lamports()? += fee;
        **ctx.accounts.winner_vault.to_account_info().try_borrow_mut_lamports()? +=
            total - fee;
        Ok(())
    }

    /// Host backs out of a vault-funded match before anyone joined: the
    /// stake returns to the host's vault, rent to the host wallet-side too
    /// (everything goes to the vault for simplicity).
    pub fn cancel_vault(ctx: Context<CancelVault>) -> Result<()> {
        let m = &ctx.accounts.match_account;
        require!(m.funded == Funding::Vault as u8, EscrowError::WrongFunding);
        require!(m.state == MatchState::Open as u8, EscrowError::NotCancellable);
        ctx.accounts.match_account.state = MatchState::Cancelled as u8;
        let escrow_info = ctx.accounts.match_account.to_account_info();
        let total = escrow_info.lamports();
        **escrow_info.try_borrow_mut_lamports()? = 0;
        **ctx.accounts.vault.to_account_info().try_borrow_mut_lamports()? += total;
        Ok(())
    }

    /// Timeout backstop for vault-funded matches: stakes return to both
    /// vaults; rent goes to the host's vault.
    pub fn timeout_refund_vault(ctx: Context<TimeoutRefundVault>) -> Result<()> {
        let m = &ctx.accounts.match_account;
        require!(m.funded == Funding::Vault as u8, EscrowError::WrongFunding);
        require!(m.state == MatchState::Locked as u8, EscrowError::NotLocked);
        let now = Clock::get()?.unix_timestamp;
        require!(
            now >= m.locked_at + SETTLE_TIMEOUT_SECS,
            EscrowError::TimeoutNotReached
        );
        require_keys_eq!(ctx.accounts.host_vault.owner, m.host, EscrowError::WrongVault);
        require_keys_eq!(
            ctx.accounts.challenger_vault.owner,
            m.challenger,
            EscrowError::WrongVault
        );
        let stake = m.stake;
        ctx.accounts.match_account.state = MatchState::Refunded as u8;
        let escrow_info = ctx.accounts.match_account.to_account_info();
        let total = escrow_info.lamports();
        **escrow_info.try_borrow_mut_lamports()? = 0;
        **ctx.accounts.challenger_vault.to_account_info().try_borrow_mut_lamports()? += stake;
        **ctx.accounts.host_vault.to_account_info().try_borrow_mut_lamports()? += total - stake;
        Ok(())
    }
```

- [ ] **Step 3: Add the lamport-move helper (outside the `#[program]` mod)**

```rust
/// Debit a program-owned vault and credit the match escrow, leaving the
/// vault rent-exempt. Both accounts are owned by this program, so this is a
/// direct lamport move, not a CPI.
fn move_from_vault<'info>(
    vault: &AccountInfo<'info>,
    to: &AccountInfo<'info>,
    lamports: u64,
) -> Result<()> {
    let rent_min = Rent::get()?.minimum_balance(PlayerVault::SPACE);
    let spendable = vault.lamports().saturating_sub(rent_min);
    require!(lamports <= spendable, EscrowError::InsufficientVaultBalance);
    **vault.try_borrow_mut_lamports()? -= lamports;
    **to.try_borrow_mut_lamports()? += lamports;
    Ok(())
}
```

- [ ] **Step 4: Add the account contexts**

```rust
#[derive(Accounts)]
#[instruction(seed: u64)]
pub struct CreateMatchFromVault<'info> {
    #[account(mut)]
    pub host: Signer<'info>,
    #[account(mut, seeds = [b"vault", host.key().as_ref()], bump = vault.bump)]
    pub vault: Account<'info, PlayerVault>,
    /// CHECK: only stored; the game server's pubkey that may settle.
    pub authority: UncheckedAccount<'info>,
    #[account(
        init,
        payer = host,
        space = Match::SPACE,
        seeds = [b"match", host.key().as_ref(), &seed.to_le_bytes()],
        bump
    )]
    pub match_account: Account<'info, Match>,
    pub system_program: Program<'info, System>,
}

#[derive(Accounts)]
pub struct JoinMatchFromVault<'info> {
    #[account(mut)]
    pub challenger: Signer<'info>,
    #[account(mut, seeds = [b"vault", challenger.key().as_ref()], bump = vault.bump)]
    pub vault: Account<'info, PlayerVault>,
    #[account(mut)]
    pub match_account: Account<'info, Match>,
}

#[derive(Accounts)]
pub struct SettleVault<'info> {
    #[account(mut, address = match_account.authority @ EscrowError::WrongAuthority)]
    pub authority: Signer<'info>,
    #[account(mut)]
    pub match_account: Account<'info, Match>,
    #[account(mut)]
    pub winner_vault: Account<'info, PlayerVault>,
    #[account(mut)]
    pub loser_vault: Account<'info, PlayerVault>,
}

#[derive(Accounts)]
pub struct CancelVault<'info> {
    #[account(mut, address = match_account.host @ EscrowError::WrongHost)]
    pub host: Signer<'info>,
    #[account(mut, seeds = [b"vault", host.key().as_ref()], bump = vault.bump)]
    pub vault: Account<'info, PlayerVault>,
    #[account(mut)]
    pub match_account: Account<'info, Match>,
}

#[derive(Accounts)]
pub struct TimeoutRefundVault<'info> {
    #[account(mut)]
    pub match_account: Account<'info, Match>,
    #[account(mut)]
    pub host_vault: Account<'info, PlayerVault>,
    #[account(mut)]
    pub challenger_vault: Account<'info, PlayerVault>,
}
```

(Note: `JoinMatchFromVault` and the vault-settle/refund contexts need no `system_program` — all lamport moves are direct.)

- [ ] **Step 5: Build**

```bash
export PATH="$HOME/.local/share/solana/install/active_release/bin:$PATH"
cd solana && anchor build
```

- [ ] **Step 6: Commit**

```bash
git add programs/duelverse-escrow/src/lib.rs
git commit -m "feat(solana): vault-funded match path with stats"
```

### Task 3: TS test suite for the vault

**Files:**
- Create: `solana/tests/vault.ts`

- [ ] **Step 1: Write the suite** (mirrors `tests/escrow.ts` conventions: env provider, generated keypairs, airdrops in `before`)

Covers:
- `create_vault` with deposit → vault lamports = rent + deposit; owner stored
- `deposit` adds; `withdraw` returns to wallet; withdraw beyond spendable fails (`InsufficientVaultBalance`); non-owner withdraw fails (PDA seeds mismatch)
- `set_username("PENG_42")` round-trips; `"AB"` and `"lower"` fail (`BadUsername`)
- full vault match: create_from_vault → join_from_vault → settle_vault; winner vault gains pot − fee (+match rent), authority gains fee, `wins`/`losses` increment
- `settle` (wallet variant) on a vault match fails (`WrongFunding`)
- `cancel_vault` on an open vault match returns stake (+rent) to the host's vault
- `timeout_refund_vault` before timeout fails (`TimeoutNotReached`)

Helper for reading username: `Buffer.from(v.username).toString().replace(/\0+$/, "")`.

(The full test code is written at implementation time following `escrow.ts` patterns; every assertion above is required.)

- [ ] **Step 2: Run both suites against a fresh local validator**

```bash
export PATH="$HOME/.local/share/solana/install/active_release/bin:$PATH"
cd solana
solana-test-validator -r --gossip-port 8010 &   # background
sleep 5
anchor deploy
ANCHOR_PROVIDER_URL=http://127.0.0.1:8899 ANCHOR_WALLET=~/.config/solana/id.json \
  npx ts-mocha -p tsconfig.json -t 1000000 tests/escrow.ts tests/vault.ts
```
Expected: all escrow tests still pass (regression) + all vault tests pass.

- [ ] **Step 3: Commit**

```bash
git add tests/vault.ts
git commit -m "test(solana): vault lifecycle + vault-funded match suite"
```

### Task 4: Wrap up

- [ ] **Step 1: Kill the validator, re-run the Godot smoke tests** (nothing game-side changed, sanity only): `[settings] PASS`, `[sim] PASS`.
- [ ] **Step 2: Final `git status` clean check and merge to main.**
