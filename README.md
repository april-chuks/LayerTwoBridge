# LayerTwoBridge

LayerTwoBridge is a cross-chain AMM (Automated Market Maker) liquidity pool smart contract that connects Bitcoin Layer 2 solutions with the Stacks blockchain. This contract enables seamless liquidity provision and token swaps between Bitcoin Layer 2 networks and Stacks, providing essential AMM functionality for cross-chain DeFi applications.

## Features

- **Automated Market Maker (AMM)**: Constant product formula-based token swapping
- **Liquidity Pool Management**: Create and manage token pair liquidity pools
- **Cross-Chain Bridge Support**: Framework for connecting Bitcoin Layer 2 networks
- **Fee Management**: Configurable protocol fees with basis point precision
- **Slippage Protection**: Built-in slippage tolerance for trades and liquidity operations
- **Emergency Controls**: Emergency pause functionality for security
- **SIP-010 Token Standard**: Full compatibility with Stacks fungible token standard
- **Bridge Operator System**: Authorized operator management for cross-chain operations

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity
- **Standard**: SIP-010 Fungible Token Trait
- **Clarity Version**: 2
- **Epoch**: 2.5
- **Default Fee**: 0.3% (30 basis points)
- **Maximum Fee**: 10% (1000 basis points)

## Project Structure

```
LayerTwoBridge_contract/
├── contracts/
│   └── LayerTwoBridge.clar     # Main smart contract
├── settings/
│   ├── Devnet.toml             # Development network settings
│   ├── Testnet.toml            # Testnet configuration
│   └── Mainnet.toml            # Mainnet configuration
├── Clarinet.toml               # Project configuration
├── package.json                # Node.js dependencies and scripts
└── tsconfig.json               # TypeScript configuration
```

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Stacks smart contract development tool
- [Node.js](https://nodejs.org/) (v16 or higher)
- [Git](https://git-scm.com/)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd LayerTwoBridge
```

2. Install dependencies:
```bash
cd LayerTwoBridge_contract
npm install
```

3. Check contract compilation:
```bash
clarinet check
```

4. Run tests:
```bash
npm test
```

## Usage Examples

### Creating a Liquidity Pool

```clarity
;; Create a new pool with initial liquidity
(contract-call? .LayerTwoBridge create-pool
  .token-a-contract
  .token-b-contract
  u1000000  ;; 1,000,000 tokens of A
  u2000000  ;; 2,000,000 tokens of B
)
```

### Adding Liquidity

```clarity
;; Add liquidity to an existing pool
(contract-call? .LayerTwoBridge add-liquidity
  .token-a-contract
  .token-b-contract
  u500000   ;; Amount of token A
  u1000000  ;; Amount of token B
  u100000   ;; Minimum liquidity tokens expected
)
```

### Removing Liquidity

```clarity
;; Remove liquidity from a pool
(contract-call? .LayerTwoBridge remove-liquidity
  .token-a-contract
  .token-b-contract
  u50000    ;; Liquidity tokens to burn
  u400000   ;; Minimum token A to receive
  u800000   ;; Minimum token B to receive
)
```

### Token Swapping

```clarity
;; Swap exact tokens for tokens
(contract-call? .LayerTwoBridge swap-exact-tokens-for-tokens
  .token-in-contract
  .token-out-contract
  u1000000  ;; Exact amount in
  u950000   ;; Minimum amount out (accounting for slippage)
)
```

### Querying Pool Information

```clarity
;; Get pool data
(contract-call? .LayerTwoBridge get-pool
  'SP1HTBVD3S14RZAWZZ7KNP7FA6S2...  ;; Token A address
  'SP2HTBVD3S14RZAWZZ7KNP7FA6S2...  ;; Token B address
)

;; Get user liquidity position
(contract-call? .LayerTwoBridge get-user-liquidity
  'SP3HTBVD3S14RZAWZZ7KNP7FA6S2...  ;; User address
  'SP1HTBVD3S14RZAWZZ7KNP7FA6S2...  ;; Token A address
  'SP2HTBVD3S14RZAWZZ7KNP7FA6S2...  ;; Token B address
)
```

## Contract Functions Documentation

### Public Functions

#### Pool Management
- `create-pool(token-a, token-b, initial-a, initial-b)` - Initialize a new liquidity pool
- `add-liquidity(token-a, token-b, amount-a, amount-b, min-liquidity)` - Add liquidity to existing pool
- `remove-liquidity(token-a, token-b, liquidity-amount, min-a, min-b)` - Remove liquidity from pool

#### Trading
- `swap-exact-tokens-for-tokens(token-in, token-out, amount-in, min-amount-out)` - Execute token swap

#### Administrative
- `set-protocol-fee(new-fee)` - Update protocol fee (owner only)
- `set-emergency-pause(pause)` - Toggle emergency pause state (owner only)
- `set-bridge-operator(operator, authorized)` - Manage bridge operators (owner only)

#### Cross-Chain Bridge (Future)
- `register-bridge-token(stacks-token, l2-token-id, l2-network)` - Register bridge token mapping (owner only)

### Read-Only Functions

- `get-pool(token-a, token-b)` - Retrieve pool information
- `get-user-liquidity(user, token-a, token-b)` - Get user's liquidity position
- `get-amount-out(amount-in, reserve-in, reserve-out, fee-rate)` - Calculate swap output
- `get-amount-in(amount-out, reserve-in, reserve-out, fee-rate)` - Calculate required input
- `get-bridge-token(stacks-token)` - Get bridge token mapping
- `is-bridge-operator(operator)` - Check bridge operator authorization
- `get-contract-info()` - Get contract state information

### Error Codes

- `ERR-OWNER-ONLY (u100)` - Function restricted to contract owner
- `ERR-NOT-AUTHORIZED (u101)` - Unauthorized access attempt
- `ERR-INVALID-AMOUNT (u102)` - Invalid amount specified
- `ERR-INSUFFICIENT-BALANCE (u103)` - Insufficient token balance
- `ERR-INSUFFICIENT-LIQUIDITY (u104)` - Insufficient pool liquidity
- `ERR-INVALID-TOKEN (u105)` - Invalid token contract
- `ERR-POOL-NOT-EXISTS (u106)` - Pool does not exist
- `ERR-POOL-ALREADY-EXISTS (u107)` - Pool already exists
- `ERR-SLIPPAGE-TOO-HIGH (u108)` - Slippage exceeds tolerance
- `ERR-INVALID-FEE (u109)` - Invalid fee configuration

## Deployment Guide

### Local Development (Devnet)

1. Start Clarinet console:
```bash
clarinet console
```

2. Deploy the contract:
```clarity
(contract-call? .LayerTwoBridge get-contract-info)
```

### Testnet Deployment

1. Configure testnet settings in `settings/Testnet.toml`
2. Deploy using Clarinet:
```bash
clarinet deploy --testnet
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`
2. Ensure thorough testing on testnet
3. Deploy using Clarinet:
```bash
clarinet deploy --mainnet
```

## Testing

Run the test suite:

```bash
# Run all tests
npm test

# Run tests with coverage and cost analysis
npm run test:report

# Watch mode for development
npm run test:watch
```

## Security Notes

### Important Considerations

1. **Emergency Pause**: The contract includes an emergency pause mechanism that can halt all trading and liquidity operations
2. **Owner Privileges**: The contract owner has significant control including fee setting and emergency pause
3. **Slippage Protection**: Always specify appropriate slippage tolerance for trades
4. **Bridge Operations**: Cross-chain bridge functionality requires careful operator management
5. **Token Validation**: Ensure only trusted SIP-010 compliant tokens are used

### Best Practices

- Always test on devnet/testnet before mainnet deployment
- Use appropriate slippage tolerances (typically 0.5-3%)
- Monitor pool reserves and liquidity levels
- Regularly review bridge operator permissions
- Keep emergency pause functionality accessible for critical situations

### Audit Recommendations

- Formal security audit recommended before mainnet deployment
- Test all edge cases including low liquidity scenarios
- Verify mathematical calculations for precision and overflow protection
- Review cross-chain bridge integration security

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Ensure all tests pass
6. Submit a pull request

## License

This project is licensed under the ISC License.

## Support

For questions, issues, or contributions, please open an issue on the project repository.