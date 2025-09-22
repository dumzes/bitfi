# bitfi

A decentralized Bitcoin lending protocol built on Stacks blockchain, enabling users to lend and borrow STX-pegged assets with deterministic interest accrual.

## Overview

BitFi Core Money Market is the MVP implementation of a decentralized lending protocol that solves real-world problems in the Bitcoin DeFi ecosystem:

- **Capital Efficiency**: Unlock liquidity from idle Bitcoin-related assets without selling
- **Yield Generation**: Earn interest on supplied assets through algorithmic interest rates
- **Decentralized Access**: Permissionless lending and borrowing without traditional banking intermediaries
- **Transparent Pricing**: On-chain interest rate calculations based on supply and demand

## Features

### Core Functionality
- **Supply/Deposit**: Lend assets to earn interest with automatic compound accrual
- **Withdraw**: Remove supplied assets (subject to liquidity availability)
- **Borrow**: Take loans against supplied collateral
- **Repay**: Pay back borrowed amounts with accrued interest

### Interest Rate Model
- **Utilization-based**: Interest rates automatically adjust based on market utilization
- **Deterministic**: On-chain formula ensures predictable and transparent pricing
- **Compound Interest**: Automatic interest accrual without gas-intensive loops

### Market Mechanics
- **Per-asset Pools**: Individual accounting for each supported asset
- **Liquidity Tracking**: Real-time monitoring of total supply and borrowed amounts
- **Index-based Accrual**: Efficient interest calculation using supply/borrow indices

## Smart Contract Architecture

### Core Data Structures

#### Markets Map
Tracks per-asset market data including:
- Total supply and borrowed amounts
- Supply and borrow indices for interest accrual
- Interest rate parameters (base rate, slope rate)
- Risk parameters (collateral factor, liquidation threshold)

#### User Positions Map
Stores individual user positions per asset:
- Supply and borrow balances
- Index snapshots for interest calculation
- Last update timestamps

### Key Functions

#### Admin Functions
- `initialize-market`: Set up new lending markets with risk parameters

#### Core Lending Functions
- `supply`: Deposit assets to earn interest
- `withdraw`: Remove supplied assets
- `borrow`: Take loans against collateral
- `repay`: Pay back borrowed amounts

#### Read-only Functions
- `get-market-info`: Retrieve market statistics
- `get-user-position`: Check user's positions
- `get-utilization-rate`: Current market utilization
- `get-interest-rate`: Current interest rates

## Real-World Problem Solving

### 1. Bitcoin Capital Efficiency
Traditional Bitcoin holders face a choice: hold for appreciation or sell for liquidity. BitFi enables Bitcoin-related asset holders to maintain exposure while accessing liquidity through collateralized lending.

### 2. Yield Generation in Bitcoin Ecosystem
Bitcoin natively doesn't generate yield. BitFi creates yield opportunities for Bitcoin-adjacent assets on Stacks, enabling passive income generation.

### 3. Decentralized Financial Services
Eliminates reliance on centralized lending platforms that can freeze funds, change terms, or face regulatory issues. All operations are governed by transparent smart contracts.

### 4. Algorithmic Interest Rates
Removes human bias and manipulation from interest rate setting. Rates automatically adjust based on supply and demand, ensuring fair market pricing.

## Technical Specifications

### Precision and Calculations
- 6 decimal place precision (1,000,000 = 1.0)
- Interest accrual based on block height progression
- Compound interest using index-based calculations

### Interest Rate Formula
\`\`\`
utilization = totalBorrowed / totalSupply
interestRate = baseRate + (utilization * slopeRate)
\`\`\`

### Security Features
- Owner-only market initialization
- Input validation on all public functions
- Overflow protection in calculations
- Market activity controls

## Installation and Testing

### Prerequisites
- Clarinet 3.6.1 or later
- Stacks blockchain development environment

### Setup
\`\`\`bash
# Clone the repository
git clone <repository-url>
cd bitfi-core-money-market

# Install Clarinet (if not already installed)
# Follow instructions at: https://github.com/hirosystems/clarinet

# Run tests
clarinet test
\`\`\`

### Testing
The contract includes comprehensive tests covering:
- Market initialization
- Supply and withdraw operations
- Borrow and repay functionality
- Interest rate calculations
- Edge cases and error conditions

## Deployment

### Local Development
\`\`\`bash
# Start local blockchain
clarinet integrate

# Deploy contracts
clarinet deploy --testnet
\`\`\`

### Testnet Deployment
\`\`\`bash
# Deploy to Stacks testnet
clarinet deploy --testnet
\`\`\`

## Usage Examples

### Initialize a Market
```clarity
(contract-call? .bitfi-core initialize-market 
  'SP1234...ASSET-CONTRACT  ;; Asset principal
  u50000                    ;; 5% base rate
  u100000                   ;; 10% slope rate
  u800000                   ;; 80% collateral factor
  u850000                   ;; 85% liquidation threshold
  u50000                    ;; 5% liquidation bonus
  u100000)                  ;; 10% reserve factor
