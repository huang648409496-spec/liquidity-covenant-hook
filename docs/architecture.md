# Architecture

Liquidity Covenant Hook is split into four parts:

1. Hook logic
2. Covenant Vault
3. Covenant-aware liquidity router
4. Uniswap V4 BaseHook adapter
5. Initialized V4 pool on X Layer
6. Pool Passport frontend

## Lifecycle

```text
LP adds liquidity
  -> router passes covenant mode through hook data
  -> hook records covenant metadata
  -> PoolPassportUpdated event emits

LP removes liquidity
  -> hook checks unlock block
  -> mature exit emits CovenantCompleted
  -> early exit routes penalty to CovenantVault
  -> PoolPassportUpdated event emits
```

## Contracts

### LiquidityCovenantHook

Stores covenant positions and pool-level covenant statistics.

Main functions:

- `openCovenant`
- `previewClose`
- `closeCovenant`
- `getPoolStats`
- `poolScore`

### CovenantVault

Stores early-exit fee balances by pool and token.

Main functions:

- `fund`
- `balanceOf`
- `setHook`
- `setTreasury`

### CovenantLiquidityRouter

MVP adapter that supplies canonical LP identity and covenant metadata. Production wiring should adapt this to the official Uniswap v4 PositionManager and Hook callbacks.

### LiquidityCovenantV4Hook

Minimal official V4 adapter that inherits Uniswap's `BaseHook`.

Main callback mapping:

- `afterAddLiquidity` decodes `CovenantHookData`, computes the V4 pool id, and opens a covenant in the core contract.
- `afterRemoveLiquidity` decodes the covenant id, uses V4 balance deltas as the returned amount basis, and closes the covenant in the core contract.

The adapter is deployed on X Layer, authorized as the covenant core router, and used as the Hook address for an initialized V4 pool.

## Why a Router

V4 Hook callbacks do not always expose the end LP or trader directly. The MVP uses a trusted covenant router to avoid ambiguous identity handling and to make the demo deterministic.

## Production Integration Notes

The standalone contracts now have a minimal v4 `BaseHook` adapter:

- `openCovenant` maps to `afterAddLiquidity` in `LiquidityCovenantV4Hook`.
- `closeCovenant` maps to `afterRemoveLiquidity` in `LiquidityCovenantV4Hook`.
- covenant metadata should come from `hookData`.
- Hook permissions include liquidity callbacks via address bits `0x0500`.
- the demo V4 pool is initialized through the official X Layer `PoolManager`.
- production settlement should use V4 custom accounting instead of Vault pull allowance.
