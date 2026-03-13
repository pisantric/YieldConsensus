# YieldConsensus

**Version:** 1.0.0

YieldConsensus is a Clarity smart contract deployed on the Stacks blockchain that coordinates consensus-driven yield management. Investors vote on how profits are allocated -- distributed to stakeholders or reinvested -- through a structured proposal, voting, and ratification lifecycle.

---

## Overview

YieldConsensus enables decentralized governance over profit allocation. The contract manages a treasury of deposited profits and allows registered investors to propose, vote on, and execute yield distribution and reinvestment plans. Voting power is weighted by share ownership, and proposals must meet both quorum and approval thresholds to pass.

---

## Features

- **Investor Registry** -- Admin-managed registry of investors with configurable share allocations that determine voting weight.
- **Treasury Management** -- Accept profit deposits in STX, track balances, and allocate funds through governance.
- **Proposal System** -- Investors create proposals specifying how treasury funds should be split between distribution and reinvestment.
- **Share-Weighted Voting** -- Votes are weighted by the number of shares an investor holds, ensuring proportional influence.
- **Quorum and Approval Thresholds** -- Proposals require 50% of total shares participating (quorum) and 60% approval of votes cast to pass.
- **Time-Bound Voting** -- Each proposal has a fixed voting window of 1,008 blocks (approximately 7 days).
- **Ratification and Execution** -- Separate ratification and execution steps ensure transparency and allow anyone to trigger finalization.
- **Claimable Distributions** -- After execution, investor distributions are allocated proportionally and claimed individually.
- **Reinvestment Pool** -- Funds earmarked for reinvestment are tracked separately and withdrawn by the admin for operational use.
- **Protocol Statistics** -- On-chain read-only functions provide full transparency into treasury, distributions, and voting outcomes.

---

## Contract Constants

| Constant | Value | Description |
|---|---|---|
| `VOTING_DURATION` | `u1008` | Voting window in blocks (~7 days) |
| `QUORUM_THRESHOLD` | `u50` | Minimum percentage of total shares that must vote |
| `APPROVAL_THRESHOLD` | `u60` | Percentage of votes-for required for approval |
| `PROPOSAL_TYPE_DISTRIBUTION` | `u1` | Proposal type: profit distribution |
| `PROPOSAL_TYPE_REINVESTMENT` | `u2` | Proposal type: reinvestment mandate |

---

## Error Codes

| Code | Constant | Description |
|---|---|---|
| `u1000` | `ERR_UNAUTHORIZED` | Caller is not the contract owner |
| `u1001` | `ERR_NOT_INVESTOR` | Principal is not a registered investor |
| `u1002` | `ERR_ALREADY_INVESTOR` | Principal is already registered |
| `u1003` | `ERR_PROPOSAL_NOT_FOUND` | Proposal ID does not exist |
| `u1004` | `ERR_PROPOSAL_NOT_ACTIVE` | Proposal is no longer active |
| `u1005` | `ERR_ALREADY_VOTED` | Investor has already voted on this proposal |
| `u1006` | `ERR_PROPOSAL_EXPIRED` | Voting period has ended |
| `u1007` | `ERR_INVALID_AMOUNT` | Amount must be greater than zero |
| `u1008` | `ERR_INSUFFICIENT_TREASURY` | Treasury does not have enough funds |
| `u1009` | `ERR_PROPOSAL_NOT_RATIFIED` | Proposal has not been ratified |
| `u1010` | `ERR_ALREADY_EXECUTED` | Proposal has already been executed or distribution already claimed |
| `u1011` | `ERR_INVALID_PERCENTAGES` | Distribution and reinvestment percentages must sum to 100 |
| `u1012` | `ERR_VOTING_PERIOD_ACTIVE` | Voting period has not yet ended |
| `u1013` | `ERR_ZERO_SHARES` | Share count must be greater than zero |
| `u1014` | `ERR_CLAIM_NOT_AVAILABLE` | No claimable distribution exists for this investor and proposal |

---

## Contract Functions

### Admin Functions

#### `register-investor`

```
(register-investor (who principal) (shares uint)) -> (response uint uint)
```

Registers a new investor with a specified number of shares. Only callable by the contract owner. The investor must not already be registered, and shares must be greater than zero. Updates the total share supply and investor count.

**Parameters:**

- `who` -- The principal address of the investor to register.
- `shares` -- The number of shares to assign.

**Returns:** The number of shares assigned.

---

#### `update-investor-shares`

```
(update-investor-shares (who principal) (new-shares uint)) -> (response uint uint)
```

Updates the share count for an existing investor. Only callable by the contract owner. Adjusts the total share supply accordingly.

**Parameters:**

- `who` -- The principal address of the investor to update.
- `new-shares` -- The new share count (must be greater than zero).

**Returns:** The updated share count.

---

#### `deposit-profits`

```
(deposit-profits (amount uint)) -> (response uint uint)
```

Deposits STX into the contract treasury. Any principal can call this function. The deposited amount is transferred from the caller to the contract and added to the treasury balance.

**Parameters:**

- `amount` -- The amount of STX (in microSTX) to deposit.

**Returns:** The deposited amount.

---

#### `withdraw-reinvestment`

```
(withdraw-reinvestment (amount uint) (recipient principal)) -> (response uint uint)
```

Withdraws STX from the reinvestment pool. Only callable by the contract owner. Used to deploy reinvestment funds for operational purposes.

**Parameters:**

- `amount` -- The amount of STX to withdraw from the reinvestment pool.
- `recipient` -- The principal to receive the withdrawn funds.

**Returns:** The withdrawn amount.

---

### Proposal Functions

#### `create-proposal`

```
(create-proposal (title (string-ascii 64)) (amount uint) (proposal-type uint) (distribution-pct uint) (reinvestment-pct uint)) -> (response uint uint)
```

Creates a new profit-sharing proposal. Only registered investors can create proposals. The requested amount must not exceed the treasury balance, and the distribution and reinvestment percentages must sum to 100.

**Parameters:**

- `title` -- A short description of the proposal (max 64 ASCII characters).
- `amount` -- The total amount of STX to allocate from the treasury.
- `proposal-type` -- Either `u1` (distribution) or `u2` (reinvestment).
- `distribution-pct` -- Percentage of the amount to distribute to investors (0-100).
- `reinvestment-pct` -- Percentage of the amount to reinvest (0-100).

**Returns:** The new proposal ID.

---

#### `vote`

```
(vote (proposal-id uint) (vote-for bool)) -> (response bool uint)
```

Casts a share-weighted vote on an active proposal. The caller must be a registered investor who has not already voted on this proposal. The vote must be cast before the voting period ends.

**Parameters:**

- `proposal-id` -- The ID of the proposal to vote on.
- `vote-for` -- `true` to vote in favor, `false` to vote against.

**Returns:** The vote cast.

---

#### `ratify-proposal`

```
(ratify-proposal (proposal-id uint)) -> (response bool uint)
```

Finalizes a proposal after its voting period has ended. Any principal can trigger ratification. The function checks whether quorum and approval thresholds are met and marks the proposal accordingly. The proposal is deactivated regardless of outcome.

**Parameters:**

- `proposal-id` -- The ID of the proposal to ratify.

**Returns:** `true` if the proposal passed, `false` if it failed.

---

#### `execute-proposal`

```
(execute-proposal (proposal-id uint)) -> (response {distributed: uint, reinvested: uint} uint)
```

Executes a ratified proposal by deducting funds from the treasury and allocating them to the distribution pool and reinvestment pool according to the proposal's percentages. Can only be called once per ratified proposal.

**Parameters:**

- `proposal-id` -- The ID of the ratified proposal to execute.

**Returns:** A tuple containing the `distributed` and `reinvested` amounts.

---

#### `allocate-distribution`

```
(allocate-distribution (proposal-id uint) (investor principal)) -> (response uint uint)
```

Calculates and records the claimable distribution amount for a specific investor on an executed proposal. The amount is proportional to the investor's share of total shares. Called by the admin after proposal execution.

**Parameters:**

- `proposal-id` -- The ID of the executed proposal.
- `investor` -- The principal of the investor to allocate for.

**Returns:** The allocated distribution amount.

---

#### `claim-distribution`

```
(claim-distribution (proposal-id uint)) -> (response uint uint)
```

Allows an investor to claim their allocated distribution from an executed proposal. Transfers the claimable STX from the contract to the caller. Each investor can claim only once per proposal.

**Parameters:**

- `proposal-id` -- The ID of the proposal to claim from.

**Returns:** The claimed amount.

---

### Read-Only Functions

#### `get-proposal`

```
(get-proposal (proposal-id uint)) -> (optional {proposer, proposal-type, title, amount, distribution-pct, reinvestment-pct, votes-for, votes-against, total-votes-cast, start-block, end-block, is-active, is-executed, is-ratified})
```

Returns the full details of a proposal, or `none` if the proposal does not exist.

---

#### `get-shares`

```
(get-shares (who principal)) -> (optional uint)
```

Returns the share count for a given investor, or `none` if the principal is not registered.

---

#### `get-treasury-balance`

```
(get-treasury-balance) -> uint
```

Returns the current treasury balance.

---

#### `get-reinvestment-pool`

```
(get-reinvestment-pool) -> uint
```

Returns the current reinvestment pool balance.

---

#### `get-total-shares`

```
(get-total-shares) -> uint
```

Returns the total number of shares across all investors.

---

#### `get-investor-count`

```
(get-investor-count) -> uint
```

Returns the total number of registered investors.

---

#### `get-vote`

```
(get-vote (proposal-id uint) (voter principal)) -> (optional bool)
```

Returns the vote record for a specific voter on a specific proposal, or `none` if no vote was cast.

---

#### `get-claim-status`

```
(get-claim-status (proposal-id uint) (investor principal)) -> bool
```

Returns whether an investor has claimed their distribution for a given proposal.

---

#### `get-claimable`

```
(get-claimable (proposal-id uint) (investor principal)) -> uint
```

Returns the claimable distribution amount for an investor on a given proposal. Returns `u0` if no allocation exists.

---

#### `get-next-proposal-id`

```
(get-next-proposal-id) -> uint
```

Returns the ID that will be assigned to the next proposal created.

---

#### `get-protocol-stats`

```
(get-protocol-stats) -> {treasury, reinvestment-pool, total-distributed, total-reinvested, total-shares, investor-count, proposals-created}
```

Returns a summary of protocol-wide statistics including treasury balance, pool balances, historical totals, and investor metrics.

---

#### `get-proposal-outcome`

```
(get-proposal-outcome (proposal-id uint)) -> (response {quorum-met, approval-met, passed, votes-for, votes-against, total-votes-cast, is-ratified, is-executed} uint)
```

Evaluates and returns the current voting outcome for a proposal, including whether quorum and approval thresholds have been met.

---

## Proposal Lifecycle

1. **Deposit** -- Profits are deposited into the treasury via `deposit-profits`.
2. **Propose** -- A registered investor creates a proposal specifying the amount and the split between distribution and reinvestment.
3. **Vote** -- Investors cast share-weighted votes during the voting window (1,008 blocks).
4. **Ratify** -- After the voting window closes, anyone calls `ratify-proposal` to finalize the outcome based on quorum (50%) and approval (60%) thresholds.
5. **Execute** -- If ratified, `execute-proposal` deducts funds from the treasury and allocates them to distribution and reinvestment pools.
6. **Allocate** -- The admin calls `allocate-distribution` for each investor to calculate their proportional share of the distribution.
7. **Claim** -- Each investor calls `claim-distribution` to receive their STX.

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v2.0 or later)
- [Stacks CLI](https://docs.stacks.co/) (for mainnet/testnet deployment)

### Setup

1. Install Clarinet:

```bash
brew install clarinet
```

Or download from the [Clarinet releases page](https://github.com/hirosystems/clarinet/releases).

2. Create a new Clarinet project:

```bash
clarinet new yield-consensus
cd yield-consensus
```

3. Add the contract to the project. Place the contract source in `contracts/yield-consensus.clar`.

4. Register the contract in `Clarinet.toml`:

```toml
[contracts.yield-consensus]
path = "contracts/yield-consensus.clar"
clarity_version = 2
epoch = 2.5
```

5. Verify the contract compiles:

```bash
clarinet check
```

---

## Testing

Run the built-in Clarinet test suite:

```bash
clarinet test
```

Launch the interactive Clarinet console for manual testing:

```bash
clarinet console
```

### Console Examples

Register an investor:

```clarity
(contract-call? .yield-consensus register-investor 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM u1000)
```

Deposit profits:

```clarity
(contract-call? .yield-consensus deposit-profits u500000)
```

Create a proposal (70% distribution, 30% reinvestment):

```clarity
(contract-call? .yield-consensus create-proposal "Q1 Profit Distribution" u500000 u1 u70 u30)
```

Cast a vote:

```clarity
(contract-call? .yield-consensus vote u1 true)
```

Check protocol stats:

```clarity
(contract-call? .yield-consensus get-protocol-stats)
```

---

## Deployment

### Testnet

1. Configure your deployment settings in `settings/Testnet.toml` with your deployer wallet mnemonic and Stacks testnet node URL.

2. Generate a deployment plan:

```bash
clarinet deployments generate --testnet
```

3. Deploy:

```bash
clarinet deployments apply --testnet
```

### Mainnet

1. Configure `settings/Mainnet.toml` with your deployer wallet and a Stacks mainnet node URL.

2. Generate the deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Review the generated plan carefully, then deploy:

```bash
clarinet deployments apply --mainnet
```

### Post-Deployment

After deployment, the contract owner (deployer) should:

1. Register all investors with their respective share allocations using `register-investor`.
2. Deposit initial profits into the treasury using `deposit-profits`.
3. Communicate the contract address to investors so they can create proposals and vote.

---

## Security Considerations

- **Admin Privileges** -- The contract owner (deployer) has exclusive access to investor registration, share updates, distribution allocation, and reinvestment withdrawals. There is no mechanism to transfer ownership.
- **Integer Division** -- Share calculations use integer division, which may result in minor rounding losses. Dust amounts from rounding remain in the contract.
- **No Investor Removal** -- The contract does not include a function to deregister investors or set shares to zero. Share updates require a non-zero value.
- **Single Vote** -- Investors cannot change their vote once cast. There is no delegation mechanism.
- **Manual Allocation** -- Distribution allocation is performed per-investor by the admin rather than automatically, requiring a separate transaction for each investor.

---

## License

This project is provided as-is with no warranty. Use at your own risk. Review all code thoroughly before deployment.