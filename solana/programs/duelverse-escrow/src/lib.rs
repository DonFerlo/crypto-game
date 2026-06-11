use anchor_lang::prelude::*;
use anchor_lang::system_program;

declare_id!("Fg6PaFpoGXkYsidMpWTK6W2BeZ7FEfcYkg476zPFsLnS");

/// House fee taken from the pot on settlement, in basis points (3%).
pub const FEE_BPS: u64 = 300;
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
    pub bump: u8,
}

impl Match {
    pub const SPACE: usize = 8 + 32 * 3 + 8 + 1 + 8 + 8 + 8 + 1;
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
}
