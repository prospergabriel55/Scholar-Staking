# Peer-Funded Research DAO Smart Contract

## Overview

A decentralized autonomous organization (DAO) built on the Stacks blockchain that enables researchers to collaborate on peer-reviewed projects, submit academic work to the community, vote on funding proposals, and earn reputation through contributions. The platform uses token-weighted governance where members stake STX to gain voting power and participate in the research ecosystem.

## Core Features

### Membership System
- Register as a member by staking STX tokens
- Increase stake to gain more voting power
- Earn reputation points through platform contributions
- Track member activity including proposals, votes, and publications

### Governance and Funding
- Create funding proposals with customizable voting periods
- Token-weighted voting based on stake and reputation
- Automatic proposal execution when passing threshold is met
- Treasury management for community funds

### Research Publication
- Publish research papers with IPFS content hashing
- Support for multiple co-authors and contributors
- Peer review system with rating mechanism
- Track paper metrics including review count and average rating

### Collaboration
- Start research collaboration projects
- Organize teams with up to 20 members
- Track project lifecycle and team composition

## Contract Constants

### Minimum Requirements
- Minimum stake amount: 1,000,000 micro-STX (1 STX)
- Proposal fee: 500,000 micro-STX (0.5 STX)
- Minimum voting period: 144 blocks (approximately 1 day)
- Maximum voting period: 10,080 blocks (approximately 70 days)

### Limits
- Maximum funding cap per proposal: 100,000,000,000 micro-STX (100,000 STX)
- Maximum fee rate: 1,000 (10%)
- Maximum contributors per paper: 10
- Maximum team members per project: 20

## Public Functions

### Membership Management

#### `join-as-member`
Register as a new DAO member by staking STX tokens.

**Parameters:**
- `stake-amount` (uint): Amount of STX to stake (minimum 1,000,000 micro-STX)

**Returns:** Member ID

**Example:**
```clarity
(contract-call? .research-dao join-as-member u1000000)
```

#### `increase-member-stake`
Increase your staked amount to gain more voting power.

**Parameters:**
- `additional-stake` (uint): Additional STX amount to stake

**Returns:** New total stake amount

### Proposal Management

#### `create-funding-proposal`
Submit a new funding proposal for community voting.

**Parameters:**
- `title` (string-ascii 100): Proposal title
- `description` (string-ascii 500): Detailed description
- `amount-requested` (uint): Funding amount in micro-STX
- `voting-duration` (uint): Voting period in blocks (144-10080)
- `category` (string-ascii 50): Proposal category

**Returns:** Proposal ID

**Costs:** 500,000 micro-STX proposal fee

#### `vote-on-proposal`
Cast a weighted vote on an active proposal.

**Parameters:**
- `proposal-id` (uint): ID of the proposal
- `vote-yes` (bool): true for yes, false for no

**Returns:** Success confirmation

**Voting Weight Formula:**
```
voting_weight = (staked_amount / 100,000) + (reputation / 10)
```

#### `finalize-proposal`
Execute proposal results after voting period ends. Can be called by any member.

**Parameters:**
- `proposal-id` (uint): ID of the proposal to finalize

**Returns:** Success confirmation

**Note:** Proposals pass with 60% yes votes. Approved proposals automatically transfer funds from treasury.

### Research Paper Management

#### `publish-paper`
Publish a research paper to the platform.

**Parameters:**
- `title` (string-ascii 100): Paper title
- `abstract` (string-ascii 1000): Paper abstract
- `co-authors` (list 10 uint): List of co-author member IDs
- `ipfs-hash` (string-ascii 100): IPFS content hash
- `field` (string-ascii 50): Research field
- `is-open` (bool): Open access flag

**Returns:** Paper ID

**Reputation Earned:** 25 points

#### `review-paper`
Submit a peer review for a published paper.

**Parameters:**
- `paper-id` (uint): ID of the paper to review
- `rating` (uint): Rating from 1-10
- `review-hash` (string-ascii 100): IPFS hash of review content

**Returns:** Success confirmation

**Reputation Earned:** 15 points

**Note:** Authors cannot review their own papers.

### Collaboration Management

#### `start-collaboration`
Create a new research collaboration project.

**Parameters:**
- `title` (string-ascii 100): Project title
- `description` (string-ascii 500): Project description
- `team-members` (list 20 uint): List of team member IDs

**Returns:** Project ID

### Treasury Management

#### `deposit-to-treasury`
Deposit STX tokens to the DAO treasury. Transfers entire balance.

**Returns:** Deposited amount

#### `update-fee-rate`
Update the platform fee percentage. Owner only.

**Parameters:**
- `new-rate` (uint): New fee rate (max 1000 = 10%)

**Returns:** Success confirmation

## Read-Only Functions

### Member Queries
- `get-member`: Query member profile by ID
- `get-member-by-principal`: Query member by wallet address
- `is-member`: Check if wallet is a member

### Content Queries
- `get-proposal`: Get proposal details by ID
- `get-paper`: Get research paper by ID
- `get-project`: Get collaboration project by ID
- `get-vote-record`: Get specific vote record
- `get-review-record`: Get specific peer review

### Platform Queries
- `get-treasury-balance`: Get current treasury balance
- `get-platform-stats`: Get overall platform statistics

## Reputation System

Members earn reputation points through various activities:

- Join as member: 100 points (initial)
- Create proposal: 10 points
- Vote on proposal: 5 points
- Publish paper: 25 points
- Submit peer review: 15 points

Reputation contributes to voting weight and demonstrates platform engagement.

## Error Codes

### Access Control (100-106)
- 100: Unauthorized access
- 101: Member not found
- 102: Duplicate membership
- 103: Insufficient stake
- 104: Voting window closed
- 105: Member already voted
- 106: Not a member

### Validation (107-113)
- 107: Invalid duration
- 108: Proposal inactive
- 109: Insufficient funds
- 110: Invalid amount
- 111: Invalid rating
- 112: Invalid data
- 113: Invalid members

## Governance Model

### Voting Mechanism
- Token-weighted voting based on stake and reputation
- 60% approval threshold for proposal passage
- Voting power prevents plutocracy through reputation balance
- One vote per member per proposal

### Proposal Lifecycle
1. Creation: Member pays fee and sets parameters
2. Active: Community votes during voting period
3. Finalization: Any member executes after deadline
4. Execution: Approved proposals transfer funds automatically

### Treasury Operations
- Funded by proposal fees and direct deposits
- Disbursed through approved proposals
- Balance tracked automatically
- Owner can adjust platform fee rate

## Development and Deployment

### Prerequisites
- Stacks blockchain node or access to Stacks network
- Clarity CLI for testing
- STX tokens for deployment and testing

### Testing Considerations
- Verify stake requirements before joining
- Test proposal lifecycle from creation to execution
- Validate voting weight calculations
- Ensure treasury has sufficient funds for approved proposals
- Test edge cases for validation functions

### Security Features
- Input validation on all user-provided data
- Access control for sensitive operations
- Duplicate vote prevention
- Author self-review prevention
- Stake requirement enforcement

## Use Cases

### For Researchers
- Secure funding for research projects
- Publish work with verifiable timestamps
- Build reputation through contributions
- Collaborate with peers globally

### For Reviewers
- Earn reputation through quality peer reviews
- Influence paper visibility and credibility
- Participate in academic discourse

### For Funding Bodies
- Transparent allocation of research funds
- Community-driven decision making
- Automated disbursement processes

### For Institutions
- Decentralized research coordination
- Immutable publication records
- Merit-based reputation system