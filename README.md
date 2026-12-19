# ERC-4626 Yield Vault

[![CI](https://github.com/gauravpatkotwar/erc-4626-vault/actions/workflows/ci.yml/badge.svg)](https://github.com/gauravpatkotwar/erc-4626-vault/actions/workflows/ci.yml)

ERC-4626 Tokenized Vault — a yield-bearing vault where users deposit an underlying ERC20 and receive shares that accrue yield over time.

Built for **learning, auditing, and production extension**.

## Contracts

| Contract | Purpose |
|----------|---------|
| `ERC4626Vault.sol` | Core vault: deposit, withdraw, mint, redeem, yield harvesting |
| `MockERC20.sol` | Test ERC20 asset (USDC-like, 6 decimals) |
| `MockYieldSource.sol` | Mock yield strategy for testing harvest |

## ERC-4626 Interface

| Function | Description |
|----------|-------------|
| `asset()` | Returns the underlying ERC20 token |
| `totalAssets()` | Total underlying assets managed |
| `convertToShares/assets()` | Convert between shares and assets |
| `deposit()/mint()` | Deposit underlying, receive shares |
| `withdraw()/redeem()` | Burn shares, receive underlying |
| `preview*()` | View-only conversion estimates |
| `max*()` | Maximum deposit/withdraw/mint/redeem |
| `harvest()` | Harvest yield from strategy (owner only) |

## Key Features

- ✅ **ERC-4626 compliant** — standard vault interface
- ✅ **Yield harvesting** — owner calls `harvest()` to accrue yield
- ✅ **Protocol fee** — 10% of harvested yield goes to vault owner (fee shares)
- ✅ **ReentrancyGuard** on all state-changing functions
- ✅ **Pro-rata share value** — shares increase in value as yield accumulates
- ✅ **Comprehensive tests** — unit + fuzz + invariants
- ✅ **CI with Slither** static analysis

## Quick Start

### Prerequisites

- [Foundry](https://getfoundry.sh/)

### Install

```bash
git clone https://github.com/gauravpatkotwar/erc-4626-vault.git
cd erc-4626-vault
forge install
```

### Test

```bash
# All tests
forge test -vvv

# Fuzz with more runs
forge test --fuzz-runs 10000

# Gas snapshot
forge snapshot
```

### Deploy (local Anvil)

```bash
# Terminal 1
anvil

# Terminal 2
forge script script/Deploy.s.sol --rpc-url http://localhost:8545 \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 \
  --broadcast
```

### Deploy to Sepolia

```bash
export SEPOLIA_RPC_URL=https://eth-sepolia.g.alchemy.com/v2/YOUR_KEY
export PRIVATE_KEY=your_private_key
export ETHERSCAN_API_KEY=your_etherscan_key

forge script script/Deploy.s.sol --rpc-url $SEPOLIA_RPC_URL \
  --private-key $PRIVATE_KEY --broadcast \
  --verify --etherscan-api-key $ETHERSCAN_API_KEY
```

## How Yield Works

1. **User deposits** 1000 USDC → receives 1000 vUSDC shares (1:1 initially)
2. **Yield accumulates** — strategy generates 100 USDC yield
3. **Owner calls `harvest()`** — totalAssets grows to 1100 USDC, totalSupply stays 1000
4. **Share value increases** — 1 vUSDC now worth 1.1 USDC
5. **Fee taken** — 10% of yield (10 USDC) minted as fee shares to owner

## Project Structure

```
├── src/
│   ├── ERC4626Vault.sol     # Core vault (ERC-4626)
│   ├── MockERC20.sol        # Test asset
│   └── MockYieldSource.sol  # Mock yield strategy
├── script/
│   └── Deploy.s.sol         # Deployment script
├── test/
│   └── ERC4626Vault.t.sol   # Unit + fuzz + invariant tests
├── lib/
│   └── openzeppelin-contracts/
├── .github/workflows/ci.yml # CI: test, fmt, slither, gas
├── foundry.toml             # Foundry config
└── README.md
```

## Security Notes

- ReentrancyGuard on deposit, withdraw, mint, redeem, harvest
- Owner-only `harvest()` — prevents unauthorized yield manipulation
- Fee on yield (configurable basis points)
- Slither runs in CI for common vulnerabilities

## Learning Path

1. Read `ERC4626Vault.sol` — understand `deposit`, `withdraw`, `convertToShares`
2. Trace `testYieldIncreasesShareValue` — see how share value grows
3. Add a real yield strategy (e.g., Aave, Yearn) instead of MockYieldSource
4. Extend: withdrawal limits, emergency pause, multiple fee recipients

## License

MIT