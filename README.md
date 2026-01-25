# Decentralized StableCoin (DSC)

This project implements a decentralized, algorithmic, overcollateralized stablecoin system designed to maintain a 1:1 peg with the US Dollar. The system is architected to be censorship-resistant, decentralized (no governance), and capital-efficient while maintaining solvency through a robust liquidation mechanism.

The core system consists of two main contracts:
1.  **`DecentralizedStableCoin.sol`**: The ERC20 token contract for the stablecoin (DSC).
2.  **`DSCEngine.sol`**: The core logic handling collateral management, minting, burning, and solvency checks.

---

## DSCEngine Mechanism

The `DSCEngine` is the heart of the system. It operates on a "mint-burn" model where users deposit collateral to mint DSC tokens (creating a debt position) and burn DSC tokens to retrieve their collateral.

### 1. Core Principles
*   **Peg**: 1 DSC is pegged to $1 USD.
*   **Collateralization**: The system is **overcollateralized**. Users must deposit *more* value in crypto assets (e.g., ETH, WBTC) than the value of DSC they mint.
*   **Threshold**: The system enforces a **200% collateralization ratio**.
    *   Defined by `LIQUIDATION_THRESHOLD = 50`.
    *   This means for every $100 of DSC minted, a user must have at least $200 worth of collateral.

### 2. Key Functionalities

#### Depositing & Minting
*   **`depositCollateralAndMintDsc`**: A streamlined function that allows users to deposit allowed tokens (like WETH or WBTC) and mint DSC in a single transaction.
*   **Logic**:
    1.  User transfers collateral to the contract.
    2.  Contract updates the user's collateral balance.
    3.  Contract mints the requested DSC to the user.
    4.  **Safety Check**: The `_revertIfHealthFactorIsBroken` function checks if the user's new position is solvent (Health Factor >= 1). If not, the transaction reverts.

#### Redeeming & Burning
*   **`redeemCollateralForDsc`**: Allows users to pay back their debt and withdraw their collateral.
*   **Logic**:
    1.  User burns DSC tokens (reducing their debt).
    2.  Contract transfers the requested collateral amount back to the user.
    3.  **Safety Check**: Ensures the user remains solvent after the withdrawal (if they don't close the full position).

#### Health Factor
The system uses a "Health Factor" to determine solvency.
*   **Formula**: $$ \text{Health Factor} = \frac{\text{Collateral Value (USD)} \times \text{Liquidation Threshold}}{\text{Total DSC Minted}} $$
*   **Requirement**: A user's Health Factor must be $\ge 1$.
*   **Implementation**:
    *   The engine fetches real-time asset prices using **Chainlink Data Feeds** (`AggregatorV3Interface`).
    *   It calculates the total USD value of the user's collateral.
    *   It adjusts this value by the 50% threshold.
    *   It compares the adjusted collateral value against the user's total debt.

### 3. Liquidation Mechanism
To ensure the system is always fully backed, the protocol incentivizes third-party "liquidators" to close undercollateralized positions.

*   **Trigger**: If a user's Health Factor drops below 1 (e.g., due to a drop in collateral price), they become eligible for liquidation.
*   **Process**:
    1.  A liquidator calls the `liquidate` function, paying off (burning) a portion of the user's DSC debt.
    2.  In return, the liquidator receives an equivalent value of the user's collateral **plus a bonus**.
*   **Incentive (Liquidation Bonus)**:
    *   The system offers a **10% bonus** (`LIQUIDATION_BONUS = 10`) to liquidators.
    *   If a liquidator covers $100 of debt, they receive $110 worth of collateral.
    *   This ensures that even in market downturns, there is a financial incentive for bots/users to keep the protocol solvent.

### 4. Technical Safety Features
*   **Reentrancy Guard**: All external state-changing functions use the `nonReentrant` modifier to prevent reentrancy attacks.
*   **Price Feed Validation**: The system checks for stale or invalid data from Chainlink oracles.
*   **Token Allowlist**: Only specific, pre-approved tokens with valid price feeds can be used as collateral.

---

## DecentralizedStableCoin (DSC) Contract
This is the ERC20 token representing the stablecoin.
*   **Burnable**: Extends `ERC20Burnable`, allowing holders to destroy tokens.
*   **Ownership**: The `DSCEngine` contract is the owner of the DSC contract.
*   **Minting Rights**: Only the `DSCEngine` (the owner) has the authority to mint new DSC tokens. This ensures that new money is only entered into circulation when backed by sufficient collateral.

---

## Foundry Usage

### Build

```shell
$ forge build
```

### Test

```shell
$ forge test
```

### Format

```shell
$ forge fmt
```

### Gas Snapshots

```shell
$ forge snapshot
```

### Anvil

```shell
$ anvil
```

### Deploy

```shell
$ forge script script/Counter.s.sol:CounterScript --rpc-url <your_rpc_url> --private-key <your_private_key>
```

### Cast

```shell
$ cast <subcommand>
```

### Help

```shell
$ forge --help
$ anvil --help
$ cast --help
```
