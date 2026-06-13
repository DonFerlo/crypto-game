use anchor_lang::prelude::*;
use anchor_lang::system_program;

declare_id!("2A2Mkv1NnfMX2KzEUzHVyx1MH1MRWSyxTrFKJr6ipBY4");

/// House fee taken from the pot on settlement, in basis points (1.5%).
pub const FEE_BPS: u64 = 150;
/// After this long in LOCKED without a settle, anyone may trigger a refund.
/// This is the backstop against a crashed game server holding funds hostage.
pub const SETTLE_TIMEOUT_SECS: i64 = 3600;

#[program]
pub mod duelverse_escrow {
    use super::*;

    /// Host stakes `stake` lamports into a new match escrow. `authority` is
    /// the game server allowed to report the winner.
    pub fn create_match(ctx: Context<CreateMatch>, seed: u64, stake: u64) -> Result<()> {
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
        m.funded = Funding::Wallet as u8;
        m.bump = ctx.bumps.match_account;
        system_program::transfer(
            CpiContext::new(
                ctx.accounts.system_program.to_account_info(),
                system_program::Transfer {
                    from: ctx.accounts.host.to_account_info(),
                    to: ctx.accounts.match_account.to_account_info(),
                },
            ),
            stake,
        )
    }

    /// Challenger matches the stake; the escrow locks until settlement.
    pub fn join_match(ctx: Context<JoinMatch>) -> Result<()> {
        let m = &mut ctx.accounts.match_account;
        require!(m.funded == Funding::Wallet as u8, EscrowError::WrongFunding);
        require!(m.state == MatchState::Open as u8, EscrowError::NotJoinable);
        require_keys_neq!(ctx.accounts.challenger.key(), m.host, EscrowError::SelfPlay);
        m.challenger = ctx.accounts.challenger.key();
        m.state = MatchState::Locked as u8;
        m.locked_at = Clock::get()?.unix_timestamp;
        let stake = m.stake;
        system_program::transfer(
            CpiContext::new(
                ctx.accounts.system_program.to_account_info(),
                system_program::Transfer {
                    from: ctx.accounts.challenger.to_account_info(),
                    to: ctx.accounts.match_account.to_account_info(),
                },
            ),
            stake,
        )
    }

    /// Game server reports the winner: pot minus fee to the winner, fee to
    /// the authority, rent back to the winner. Drains the escrow to zero,
    /// which closes it.
    pub fn settle(ctx: Context<Settle>, winner: Pubkey) -> Result<()> {
        let m = &ctx.accounts.match_account;
        require!(m.funded == Funding::Wallet as u8, EscrowError::WrongFunding);
        require!(m.state == MatchState::Locked as u8, EscrowError::NotLocked);
        require!(
            winner == m.host || winner == m.challenger,
            EscrowError::NotAParticipant
        );
        require_keys_eq!(
            ctx.accounts.winner_account.key(),
            winner,
            EscrowError::WinnerAccountMismatch
        );
        let pot = m.stake.checked_mul(2).unwrap();
        let fee = pot.checked_mul(FEE_BPS).unwrap() / 10_000;
        ctx.accounts.match_account.state = MatchState::Settled as u8;
        let escrow_info = ctx.accounts.match_account.to_account_info();
        let total = escrow_info.lamports();
        **escrow_info.try_borrow_mut_lamports()? = 0;
        **ctx.accounts.authority.to_account_info().try_borrow_mut_lamports()? += fee;
        **ctx.accounts.winner_account.to_account_info().try_borrow_mut_lamports()? +=
            total - fee;
        Ok(())
    }

    /// Host backs out before anyone joined: full refund, escrow closes.
    pub fn cancel(ctx: Context<Cancel>) -> Result<()> {
        let m = &ctx.accounts.match_account;
        require!(m.funded == Funding::Wallet as u8, EscrowError::WrongFunding);
        require!(m.state == MatchState::Open as u8, EscrowError::NotCancellable);
        ctx.accounts.match_account.state = MatchState::Cancelled as u8;
        let escrow_info = ctx.accounts.match_account.to_account_info();
        let total = escrow_info.lamports();
        **escrow_info.try_borrow_mut_lamports()? = 0;
        **ctx.accounts.host.to_account_info().try_borrow_mut_lamports()? += total;
        Ok(())
    }

    /// Server never settled (crash, outage): after the timeout anyone can
    /// return both stakes. Rent goes back to the host who paid it.
    pub fn timeout_refund(ctx: Context<TimeoutRefund>) -> Result<()> {
        let m = &ctx.accounts.match_account;
        require!(m.funded == Funding::Wallet as u8, EscrowError::WrongFunding);
        require!(m.state == MatchState::Locked as u8, EscrowError::NotLocked);
        let now = Clock::get()?.unix_timestamp;
        require!(
            now >= m.locked_at + SETTLE_TIMEOUT_SECS,
            EscrowError::TimeoutNotReached
        );
        let stake = m.stake;
        ctx.accounts.match_account.state = MatchState::Refunded as u8;
        let escrow_info = ctx.accounts.match_account.to_account_info();
        let total = escrow_info.lamports();
        **escrow_info.try_borrow_mut_lamports()? = 0;
        **ctx.accounts.challenger.to_account_info().try_borrow_mut_lamports()? += stake;
        **ctx.accounts.host.to_account_info().try_borrow_mut_lamports()? += total - stake;
        Ok(())
    }

    // --- battle royale (BR-4) ----------------------------------------------

    /// Game server opens an N-player royale pool. The server pays rent and is
    /// the only key allowed to lock/settle. `payout_bps` splits the post-fee
    /// pot over up to 3 places (best-first) and must sum to 10_000.
    pub fn create_royale(
        ctx: Context<CreateRoyale>,
        seed: u64,
        entry_fee: u64,
        max_players: u8,
        payout_bps: [u16; 3],
    ) -> Result<()> {
        require!(entry_fee > 0, EscrowError::ZeroStake);
        require!(
            max_players >= 2 && max_players as usize <= ROYALE_MAX_PLAYERS,
            EscrowError::BadRoyaleSize
        );
        let sum: u64 = payout_bps.iter().map(|b| *b as u64).sum();
        require!(sum == 10_000, EscrowError::BadPayoutTable);
        let r = &mut ctx.accounts.royale;
        r.authority = ctx.accounts.authority.key();
        r.entry_fee = entry_fee;
        r.max_players = max_players;
        r.state = MatchState::Open as u8;
        r.players = [Pubkey::default(); ROYALE_MAX_PLAYERS];
        r.player_count = 0;
        r.payout_bps = payout_bps;
        r.created_at = Clock::get()?.unix_timestamp;
        r.locked_at = 0;
        r.seed = seed;
        r.bump = ctx.bumps.royale;
        Ok(())
    }

    /// A player deposits the entry fee and takes a roster slot.
    pub fn enter_royale(ctx: Context<EnterRoyale>) -> Result<()> {
        let r = &mut ctx.accounts.royale;
        require!(r.state == MatchState::Open as u8, EscrowError::NotJoinable);
        require!(
            (r.player_count as usize) < r.max_players as usize,
            EscrowError::RoyaleFull
        );
        let player = ctx.accounts.player.key();
        require!(
            !r.players[..r.player_count as usize].contains(&player),
            EscrowError::AlreadyEntered
        );
        let idx = r.player_count as usize;
        r.players[idx] = player;
        r.player_count += 1;
        let fee = r.entry_fee;
        system_program::transfer(
            CpiContext::new(
                ctx.accounts.system_program.to_account_info(),
                system_program::Transfer {
                    from: ctx.accounts.player.to_account_info(),
                    to: ctx.accounts.royale.to_account_info(),
                },
            ),
            fee,
        )
    }

    /// Server locks the roster at drop time. The on-chain 2-entrant floor:
    /// solo lobbies (bots only) can never wager.
    pub fn lock_royale(ctx: Context<AuthRoyale>) -> Result<()> {
        let r = &mut ctx.accounts.royale;
        require!(r.state == MatchState::Open as u8, EscrowError::NotJoinable);
        require!(r.player_count >= 2, EscrowError::NotEnoughPlayers);
        r.state = MatchState::Locked as u8;
        r.locked_at = Clock::get()?.unix_timestamp;
        Ok(())
    }

    /// Server reports final placements (best human first). Remaining accounts
    /// are the paid places in that order; pot minus house fee splits per
    /// `payout_bps`, rounding dust + rent go to the authority.
    pub fn settle_royale<'info>(
        ctx: Context<'_, '_, 'info, 'info, AuthRoyale<'info>>,
        placements: Vec<Pubkey>,
    ) -> Result<()> {
        let r = &ctx.accounts.royale;
        require!(r.state == MatchState::Locked as u8, EscrowError::NotLocked);
        let places = r.payout_places().min(placements.len());
        require!(places > 0, EscrowError::BadPlacements);
        require!(
            ctx.remaining_accounts.len() >= places,
            EscrowError::BadPlacements
        );
        for p in placements.iter() {
            require!(
                r.players[..r.player_count as usize].contains(p),
                EscrowError::NotAParticipant
            );
        }
        let pot = r.entry_fee.checked_mul(r.player_count as u64).unwrap();
        let fee = pot.checked_mul(FEE_BPS).unwrap() / 10_000;
        let payable = pot - fee;
        let payout_bps = r.payout_bps;
        ctx.accounts.royale.state = MatchState::Settled as u8;
        let escrow_info = ctx.accounts.royale.to_account_info();
        let total = escrow_info.lamports();
        **escrow_info.try_borrow_mut_lamports()? = 0;
        let mut paid: u64 = 0;
        for i in 0..places {
            let acc = &ctx.remaining_accounts[i];
            require_keys_eq!(acc.key(), placements[i], EscrowError::WinnerAccountMismatch);
            let cut = payable.checked_mul(payout_bps[i] as u64).unwrap() / 10_000;
            **acc.try_borrow_mut_lamports()? += cut;
            paid += cut;
        }
        // fee + rent + rounding dust to the authority (it paid the rent)
        **ctx.accounts.authority.to_account_info().try_borrow_mut_lamports()? +=
            total - paid;
        Ok(())
    }

    /// Server aborts an unlocked royale: every entrant refunded, rent back to
    /// the authority. Remaining accounts = entrants in roster order.
    pub fn cancel_royale<'info>(
        ctx: Context<'_, '_, 'info, 'info, AuthRoyale<'info>>,
    ) -> Result<()> {
        let r = &ctx.accounts.royale;
        require!(r.state == MatchState::Open as u8, EscrowError::NotCancellable);
        refund_royale_entrants(
            &ctx.accounts.royale,
            ctx.remaining_accounts,
            &ctx.accounts.authority.to_account_info(),
        )?;
        ctx.accounts.royale.state = MatchState::Cancelled as u8;
        Ok(())
    }

    /// Server never settled: after the timeout anyone may return all entry
    /// fees. Remaining accounts = entrants in roster order.
    pub fn timeout_refund_royale<'info>(
        ctx: Context<'_, '_, 'info, 'info, TimeoutRoyale<'info>>,
    ) -> Result<()> {
        let r = &ctx.accounts.royale;
        require!(r.state == MatchState::Locked as u8, EscrowError::NotLocked);
        let now = Clock::get()?.unix_timestamp;
        require!(
            now >= r.locked_at + SETTLE_TIMEOUT_SECS,
            EscrowError::TimeoutNotReached
        );
        refund_royale_entrants(
            &ctx.accounts.royale,
            ctx.remaining_accounts,
            &ctx.accounts.rent_collector.to_account_info(),
        )?;
        ctx.accounts.royale.state = MatchState::Refunded as u8;
        Ok(())
    }

    // --- player vaults ----------------------------------------------------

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
            bytes
                .iter()
                .all(|c| c.is_ascii_uppercase() || c.is_ascii_digit() || *c == b'_'),
            EscrowError::BadUsername
        );
        let mut buf = [0u8; USERNAME_LEN];
        buf[..bytes.len()].copy_from_slice(bytes);
        ctx.accounts.vault.username = buf;
        Ok(())
    }

    // --- vault-funded matches ----------------------------------------------

    /// Host opens a match staked from their vault. The host wallet still
    /// signs (and pays the match account's rent + fees); the stake itself
    /// moves vault -> escrow.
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

    /// Host backs out of a vault-funded match before anyone joined: stake
    /// (and the rent the host wallet paid) returns to the host's vault.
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
        **ctx.accounts.host_vault.to_account_info().try_borrow_mut_lamports()? +=
            total - stake;
        Ok(())
    }
}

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

/// Refund every entrant their entry fee; whatever is left (rent + dust) goes
/// to `rent_to`. Used by both cancel and timeout paths.
fn refund_royale_entrants<'info>(
    r: &Account<'info, RoyaleMatch>,
    entrant_accounts: &[AccountInfo<'info>],
    rent_to: &AccountInfo<'info>,
) -> Result<()> {
    let n = r.player_count as usize;
    require!(entrant_accounts.len() >= n, EscrowError::BadPlacements);
    let fee = r.entry_fee;
    let escrow_info = r.to_account_info();
    let total = escrow_info.lamports();
    **escrow_info.try_borrow_mut_lamports()? = 0;
    let mut paid: u64 = 0;
    for i in 0..n {
        require_keys_eq!(
            entrant_accounts[i].key(),
            r.players[i],
            EscrowError::WinnerAccountMismatch
        );
        **entrant_accounts[i].try_borrow_mut_lamports()? += fee;
        paid += fee;
    }
    **rent_to.try_borrow_mut_lamports()? += total - paid;
    Ok(())
}

#[repr(u8)]
pub enum Funding {
    Wallet = 0,
    Vault = 1,
}

#[repr(u8)]
pub enum MatchState {
    Open = 0,
    Locked = 1,
    Settled = 2,
    Cancelled = 3,
    Refunded = 4,
}

#[account]
pub struct Match {
    pub host: Pubkey,
    pub challenger: Pubkey,
    pub authority: Pubkey,
    pub stake: u64,
    pub state: u8,
    pub created_at: i64,
    pub locked_at: i64,
    pub seed: u64,
    pub funded: u8,
    pub bump: u8,
}

impl Match {
    pub const SPACE: usize = 8 + 32 * 3 + 8 + 1 + 8 + 8 + 8 + 1 + 1;
}

pub const ROYALE_MAX_PLAYERS: usize = 16;

#[account]
pub struct RoyaleMatch {
    pub authority: Pubkey,
    pub entry_fee: u64,
    pub max_players: u8,
    pub state: u8,
    pub players: [Pubkey; ROYALE_MAX_PLAYERS],
    pub player_count: u8,
    pub payout_bps: [u16; 3],
    pub created_at: i64,
    pub locked_at: i64,
    pub seed: u64,
    pub bump: u8,
}

impl RoyaleMatch {
    pub const SPACE: usize =
        8 + 32 + 8 + 1 + 1 + 32 * ROYALE_MAX_PLAYERS + 1 + 6 + 8 + 8 + 8 + 1;

    /// How many places actually pay (trailing zero bps entries don't).
    pub fn payout_places(&self) -> usize {
        self.payout_bps.iter().filter(|b| **b > 0).count()
    }
}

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

#[derive(Accounts)]
#[instruction(seed: u64)]
pub struct CreateMatch<'info> {
    #[account(mut)]
    pub host: Signer<'info>,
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
pub struct JoinMatch<'info> {
    #[account(mut)]
    pub challenger: Signer<'info>,
    #[account(mut)]
    pub match_account: Account<'info, Match>,
    pub system_program: Program<'info, System>,
}

#[derive(Accounts)]
pub struct Settle<'info> {
    #[account(mut, address = match_account.authority @ EscrowError::WrongAuthority)]
    pub authority: Signer<'info>,
    #[account(mut)]
    pub match_account: Account<'info, Match>,
    /// CHECK: validated against the `winner` argument, which is itself
    /// validated to be one of the two participants.
    #[account(mut)]
    pub winner_account: UncheckedAccount<'info>,
}

#[derive(Accounts)]
pub struct Cancel<'info> {
    #[account(mut, address = match_account.host @ EscrowError::WrongHost)]
    pub host: Signer<'info>,
    #[account(mut)]
    pub match_account: Account<'info, Match>,
}

#[derive(Accounts)]
pub struct TimeoutRefund<'info> {
    /// CHECK: validated against the stored host.
    #[account(mut, address = match_account.host @ EscrowError::WrongHost)]
    pub host: UncheckedAccount<'info>,
    /// CHECK: validated against the stored challenger.
    #[account(mut, address = match_account.challenger @ EscrowError::WrongChallenger)]
    pub challenger: UncheckedAccount<'info>,
    #[account(mut)]
    pub match_account: Account<'info, Match>,
}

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

#[derive(Accounts)]
#[instruction(seed: u64)]
pub struct CreateRoyale<'info> {
    #[account(mut)]
    pub authority: Signer<'info>,
    #[account(
        init,
        payer = authority,
        space = RoyaleMatch::SPACE,
        seeds = [b"royale", authority.key().as_ref(), &seed.to_le_bytes()],
        bump
    )]
    pub royale: Account<'info, RoyaleMatch>,
    pub system_program: Program<'info, System>,
}

#[derive(Accounts)]
pub struct EnterRoyale<'info> {
    #[account(mut)]
    pub player: Signer<'info>,
    #[account(mut)]
    pub royale: Account<'info, RoyaleMatch>,
    pub system_program: Program<'info, System>,
}

/// Authority-gated royale ops (lock, settle, cancel).
#[derive(Accounts)]
pub struct AuthRoyale<'info> {
    #[account(mut, address = royale.authority @ EscrowError::WrongAuthority)]
    pub authority: Signer<'info>,
    #[account(mut)]
    pub royale: Account<'info, RoyaleMatch>,
}

/// Timeout refund: anyone may crank it; leftovers go to `rent_collector`,
/// which must be the authority that paid the rent.
#[derive(Accounts)]
pub struct TimeoutRoyale<'info> {
    pub cranker: Signer<'info>,
    /// CHECK: validated against the stored authority.
    #[account(mut, address = royale.authority @ EscrowError::WrongAuthority)]
    pub rent_collector: UncheckedAccount<'info>,
    #[account(mut)]
    pub royale: Account<'info, RoyaleMatch>,
}

#[error_code]
pub enum EscrowError {
    #[msg("stake must be > 0")]
    ZeroStake,
    #[msg("match is not open for joining")]
    NotJoinable,
    #[msg("cannot join your own match")]
    SelfPlay,
    #[msg("match is not locked")]
    NotLocked,
    #[msg("winner is not a participant of this match")]
    NotAParticipant,
    #[msg("winner account does not match winner argument")]
    WinnerAccountMismatch,
    #[msg("only the match authority can settle")]
    WrongAuthority,
    #[msg("only the host can do this")]
    WrongHost,
    #[msg("challenger account mismatch")]
    WrongChallenger,
    #[msg("match cannot be cancelled after it locked")]
    NotCancellable,
    #[msg("settle timeout not reached yet")]
    TimeoutNotReached,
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
    #[msg("royale size must be 2-16 players")]
    BadRoyaleSize,
    #[msg("payout table must sum to 10000 bps")]
    BadPayoutTable,
    #[msg("royale roster is full")]
    RoyaleFull,
    #[msg("player already entered this royale")]
    AlreadyEntered,
    #[msg("royale needs at least 2 entrants to lock")]
    NotEnoughPlayers,
    #[msg("placements/refund accounts invalid or incomplete")]
    BadPlacements,
}
