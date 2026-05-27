# Demo Script

Target: 90-150 seconds.

## 0:00-0:15

New launch pools do not only need liquidity. They need credible liquidity.

TVL alone does not tell traders whether liquidity is committed or ready to disappear.

## 0:15-0:35

Liquidity Covenant Hook is a commitment-aware liquidity primitive for Uniswap V4 launch pools on X Layer.

LPs choose a commitment duration. If they exit early, the contracts apply a penalty, fund a Covenant Vault, and update the pool's on-chain credibility score. The demo includes a live covenant core, an authorized Uniswap V4 `BaseHook` adapter, and an initialized V4 pool on X Layer.

## 0:35-1:20

Show the Pool Passport:

1. Add flexible liquidity.
2. Add committed liquidity.
3. Score increases.
4. Trigger an early exit.
5. `CovenantBroken` appears.
6. Vault balance increases.
7. Score drops.

## 1:20-1:45

Explain the target Hook lifecycle:

- `afterAddLiquidity` records the covenant.
- `afterRemoveLiquidity` determines whether the exit is mature or broken.
- Events power the Passport UI and explorer verification.
- Production settlement moves the penalty into V4 custom accounting.

## 1:45-2:10

Close:

Liquidity Covenant Hook does not guarantee that a token is safe. It makes liquidity promises enforceable and visible at the pool level.

## Live Demo Safety

Do not run write scripts live during judging. Use already-mined transactions and read-only verification:

```powershell
npm.cmd run demo:healthcheck
```

This checks the X Layer deployment, the V4 adapter authorization, and historical covenant events without sending transactions.

Recommended recording order:

1. Run `npm.cmd run demo:healthcheck`.
2. Show `PoolManager`, `V4 adapter`, `Pool ID`, `Initialize tx`, and `DEMO HEALTHCHECK OK`.
3. Open the frontend and click `Add Covenant`, `Early Exit`, `Advance Blocks`, and `Mature Exit`.
4. End on the Deployment panel showing V4 adapter, Pool ID, Init V4 Pool TX, and historical covenant transactions.
