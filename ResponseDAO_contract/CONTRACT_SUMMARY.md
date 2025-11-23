# ResponseDAO Smart Contract

## Overview
Emergency response voting contract for time-critical decision-making featuring accelerated voting windows and oracle-verified crisis authorization.

## Key Features

### 1. Crisis Level System
- **Low (Level 1)**: 10-day voting window, 30% quorum
- **Medium (Level 2)**: 5-day voting window, 20% quorum  
- **High (Level 3)**: 1-day voting window, 15% quorum, requires oracle verification
- **Critical (Level 4)**: 6-hour voting window, 10% quorum, requires oracle verification

### 2. Oracle Verification
- Authorized oracles can verify crisis proposals
- High and Critical level proposals require oracle verification before execution
- Contract owner can add/remove oracles

### 3. Voting Power System
- Voters must register before participating
- Default voting power is 1
- Owner can adjust voter power for specific addresses

### 4. Emergency Mode
- Activated when Critical proposals pass
- Lasts 10 days
- Can be deactivated by owner or automatically after expiry

## Main Functions

### Public Functions
- `initialize()` - Set up contract and register owner as first oracle
- `register-voter()` - Register as a voter
- `add-oracle(oracle)` - Add authorized oracle (owner only)
- `remove-oracle(oracle)` - Remove oracle (owner only)
- `set-voter-power(voter, power)` - Adjust voting power (owner only)
- `create-proposal(title, description, crisis-level)` - Create emergency proposal
- `verify-crisis(proposal-id)` - Oracle verification of crisis
- `cast-vote(proposal-id, vote-for)` - Vote on a proposal
- `execute-proposal(proposal-id)` - Execute proposal after voting ends
- `deactivate-emergency-mode()` - Deactivate emergency mode

### Read-Only Functions
- `is-oracle(address)` - Check if address is authorized oracle
- `is-registered-voter(address)` - Check voter registration
- `get-voter-power(voter)` - Get voter's voting power
- `get-proposal(proposal-id)` - Get proposal details
- `get-vote(proposal-id, voter)` - Get vote details
- `get-proposal-count()` - Get total proposal count
- `get-total-voters()` - Get total registered voters
- `is-emergency-mode-active()` - Check emergency mode status
- `get-emergency-action(proposal-id)` - Get emergency action details
- `get-voting-status(proposal-id)` - Get current voting status

## Workflow

1. **Initialization**: Contract owner initializes and becomes first oracle
2. **Voter Registration**: Users register as voters
3. **Proposal Creation**: Registered voters create proposals with crisis levels
4. **Oracle Verification**: For High/Critical levels, oracles verify the crisis
5. **Voting**: Registered voters cast votes during the window
6. **Execution**: After voting ends, proposals are executed if quorum is met
7. **Emergency Mode**: Critical proposals activate emergency mode if passed

## Compilation Status
✅ Contract compiles successfully with Clarinet
⚠️  7 standard warnings about unchecked data (expected for user inputs)

## Testing
Run tests with:
```bash
npm install
npm test
```
