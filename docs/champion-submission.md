# Champion Submission Notes

## Strongest Objection

The deployed contracts are not yet a fully production-hardened Uniswap V4 liquidity product.

That is true. The project now has two layers:

1. **Live X Layer MVP**: deployed standalone covenant contracts with real on-chain `CovenantCreated`, `CovenantBroken`, `CovenantVaultFunded`, and `CovenantCompleted` events.
2. **Official V4 integration layer**: `LiquidityCovenantV4Hook` inherits Uniswap's `BaseHook`, is deployed at a permissioned hook address, is authorized as the covenant core router, and has an initialized V4 pool through the official X Layer `PoolManager`.

This is the right championship story: a working on-chain mechanism today, plus a real V4 Hook path that proves how it becomes native to Uniswap V4. The remaining production work is settlement hardening, not concept validation.

## What Is Live

- X Layer mainnet deployment metadata: `deployments/xlayer-latest.json`
- Real demo transaction evidence: `deployments/xlayer-demo-txs.json`
- V4 adapter deployment evidence: `deployments/xlayer-v4-adapter.json`
- V4 pool initialization evidence: `deployments/xlayer-v4-pool.json`
- Pool Passport frontend with explorer links: `frontend/`
- Verification scripts:
  - `scripts/verify_xlayer_deployment.ps1`
  - `scripts/verify_xlayer_demo.ps1`
  - `scripts/verify_v4_adapter.ps1`
  - `scripts/verify_v4_pool.ps1`
  - `scripts/demo_healthcheck.ps1`

## What Was Added For V4

`contracts/src/v4/LiquidityCovenantV4Hook.sol` is the minimal official V4 adapter.

It:

- imports Uniswap V4 `BaseHook`
- enables `afterAddLiquidity`
- enables `afterRemoveLiquidity`
- decodes canonical LP identity from `hookData`
- maps V4 `PoolKey` to `poolId`
- maps V4 liquidity delta to covenant liquidity
- maps V4 token delta to exit penalty basis
- calls the existing covenant core
- emits V4 adapter events for explorer verification

The adapter does not pretend to finish every production accounting edge case. Early-exit penalty settlement still uses the current Covenant Vault pull model. The next production step is V4 custom accounting so the penalty is withheld directly from removal settlement.

## Judge-Ready Answer

If asked whether this is a real V4 Hook:

> Yes. The live X Layer deployment includes the covenant core, an official Uniswap V4 `BaseHook` adapter deployed at permission bits `0x0500`, router authorization from the core to the adapter, and an initialized V4 pool through the official X Layer `PoolManager`. The remaining production work is custom accounting settlement for real user funds.

If asked what is unique:

> Most anti-rug projects score wallets or tokens off-chain. This turns LP time commitment itself into an on-chain pool primitive: commitment creation, early-exit penalty, vault funding, and pool credibility events.

If asked why it can win:

> It is narrow, visible, and demoable. A judge can see the before/after behavior in one minute, verify the event trail on X Layer, and inspect the V4 adapter that connects the mechanism to Uniswap's Hook lifecycle.

## Production Path

1. Deploy the covenant core and vault.
2. Mine a V4 Hook address whose low 14 bits equal `0x0500`:
   - `AFTER_ADD_LIQUIDITY_FLAG`
   - `AFTER_REMOVE_LIQUIDITY_FLAG`
3. Deploy `LiquidityCovenantV4Hook` at that address.
4. Set the covenant core router to the V4 adapter address.
5. Create a V4 pool with `hooks = LiquidityCovenantV4Hook`.
6. Pass `CovenantHookData` through `hookData` during V4 liquidity modification.
7. Replace Vault pull settlement with V4 custom accounting before real user funds.

Steps 1-5 are complete on X Layer mainnet for the demo deployment.

Current V4 adapter deployment:

```text
adapter: 0xE013Fc6b24d0b99a6da2068ACCCbc373Dc9F0500
salt:    0x000000000000000000000000000000000000000000000000000000000000874e
flags:   0x0500
tx:      0x06b86b8733707cef8e639ae7578aacd0fd38166f2f0cdb172c65743d6376ffcb
```

The adapter is deployed, verified, and authorized as the covenant core router.

```text
authorize tx: 0x0a94063770a2cac251f4e69f0e76a0918f34e6b01b688f59a2e48515af3aee2d
core router:  0xE013Fc6b24d0b99a6da2068ACCCbc373Dc9F0500
```

Historical standalone demo transactions remain verifiable, but new covenant writes should now go through the V4 adapter path.

Current V4 pool:

```text
pool id:       0x78c7833d96d8afe422a16dd85cfa9062650fd078c0bdad7ac8b0cd4025494ef5
initialize tx: 0x10140e80edcbf28969e17c3f103789a659d725cf64466a4578f84ae91ec2ba3a
pool manager:  0x360E68faCcca8cA495c1B759Fd9EEe466db9FB32
hook:          0xE013Fc6b24d0b99a6da2068ACCCbc373Dc9F0500
slot0:         sqrtPriceX96=79228162514264337593543950336, tick=0, fee=3000
```

## Remaining Risks

- Native currency pairs are intentionally rejected by the current adapter.
- LP identity must be passed through trusted `hookData`.
- Vault pull settlement requires token allowance from the LP.
- Production version should use V4 custom accounting for direct penalty withholding.
- Future hook deployments need HookMiner or CREATE2 planning because V4 permissions are encoded in the Hook address.
