# Liquidity Covenant Hook

**Rug-resistant launch-pool primitive for Uniswap V4 on X Layer.**

Liquidity Covenant Hook adds time-based liquidity commitments, early-exit penalties, and pool credibility scoring to launch pools. It does not claim that a token or team is safe. It makes LP behavior visible and enforceable through a covenant layer designed for Uniswap V4 Hook integration.

Current X Layer deployment status: standalone MVP contracts are live, the official Uniswap V4 `BaseHook` adapter is deployed and authorized, and a V4 pool has been initialized through the official X Layer `PoolManager`.

## What It Does

LPs can add liquidity in two modes:

| Mode | Behavior |
|---|---|
| Flexible LP | Can exit any time. Does not improve covenant score. |
| Committed LP | Selects an unlock block. Early exit pays a penalty into the Covenant Vault. Mature exit is penalty-free. |

The frontend shows a Pool Passport with:

- active committed liquidity
- completed covenants
- broken covenants
- vault balance
- pool credibility score
- latest covenant events

## MVP Surface

This repository contains:

- Solidity contracts for the covenant lifecycle, vault, router, and mock ERC20.
- Minimal Uniswap V4 `BaseHook` adapter for production integration.
- Foundry-compatible project structure.
- Static Pool Passport frontend with no package dependencies.
- Node tests for covenant math and the demo state machine.
- Deployment metadata for X Layer.
- Demo and risk docs.

## Quick Start

Run the self-contained checks:

```powershell
npm.cmd run test
npm.cmd run check:frontend
npm.cmd run forge:build
npm.cmd run forge:test
npm.cmd run demo:healthcheck
```

Run the local frontend:

```powershell
npm.cmd run dev
```

Then open:

```text
http://127.0.0.1:4173
```

## Contracts

```text
contracts/src/
  LiquidityCovenantHook.sol
  CovenantVault.sol
  MockERC20.sol
  libraries/
    CovenantMath.sol
    PoolScoreMath.sol
  interfaces/
    ICovenantVault.sol
    ILiquidityCovenantHook.sol
  routers/
    CovenantLiquidityRouter.sol
  v4/
    LiquidityCovenantV4Hook.sol
```

The Solidity MVP is intentionally standalone. It models the lifecycle that will be wired into Uniswap V4 Hook callbacks:

- `afterAddLiquidity` -> records a covenant.
- `beforeRemoveLiquidity` / `afterRemoveLiquidity` -> detects early exits.
- vault funding -> records penalty balances.
- passport events -> power the frontend.

## V4 BaseHook Adapter

`contracts/src/v4/LiquidityCovenantV4Hook.sol` is the minimal official V4 integration layer. It inherits Uniswap's `BaseHook` and enables:

- `afterAddLiquidity` -> opens a covenant in the existing covenant core.
- `afterRemoveLiquidity` -> closes a covenant and applies the current vault penalty flow.

The adapter compiles against `@uniswap/v4-core` and `@uniswap/v4-periphery`, is covered by Foundry tests, and is live on X Layer at an address with V4 permission bits `0x0500`. Production hardening still needs custom accounting if penalties should be withheld directly from V4 settlement.

## X Layer Deployment

Uniswap v4 has official X Layer mainnet deployments. See `deployments/xlayer-mainnet.json`.

Latest deployed standalone MVP and V4 contracts:

| Contract | Address |
|---|---|
| CovenantVault | `0xe075498FF594A0a2d677be7C7e5d6a2f47AED497` |
| LiquidityCovenantHook | `0xdB874164F7938b7315D888618700Cd9F8ECb34c5` |
| CovenantLiquidityRouter | `0x51b2c0F8171111862a36dA14fc4928838fa17056` |
| LiquidityCovenantV4Hook | `0xE013Fc6b24d0b99a6da2068ACCCbc373Dc9F0500` |
| PoolManager | `0x360E68faCcca8cA495c1B759Fd9EEe466db9FB32` |
| Token0 | `0x32695F3c3155Cfb31AdB9C736a73fe8B87eCFC99` |
| Token1 | `0xe48f31f68Ec4d6c1BB83E24fe9F354B7D205E80D` |

Read-only verification:

```powershell
.\scripts\verify_xlayer_deployment.ps1
```

Historical on-chain demo events are already mined. The original write script is kept for reference:

```powershell
.\scripts\run_xlayer_demo.ps1
```

Do not rerun this script after V4 adapter authorization unless you intentionally switch the core router back. The old standalone router is no longer authorized for new core writes. Use `npm.cmd run demo:healthcheck` for judging and recording.

Demo transaction hashes:

| Action | Tx Hash |
|---|---|
| Add long committed liquidity for broken exit | `0x69339f6780dadc366ec19a21dd637226f58a26fbb894302cc74a40f474af63b8` |
| Break long covenant early | `0xb8dceac839fab4a4cf3de0f653b4e79b5e85f70663448473e9a5ba8b75d0d10e` |
| Add committed liquidity for mature exit | `0xcdbe4870c99f4b657e6bdea25733232836d730342afea65c996584844a76490a` |
| Complete matured covenant | `0x35e3222152aac3afca8df9388c9fa116833097b76400e1e9a76fd057ad5e56fb` |

Verify demo events:

```powershell
.\scripts\verify_xlayer_demo.ps1
```

Deployed V4 adapter:

```text
Adapter:    0xE013Fc6b24d0b99a6da2068ACCCbc373Dc9F0500
Hook flags: 0x0500
Deploy tx:  0x06b86b8733707cef8e639ae7578aacd0fd38166f2f0cdb172c65743d6376ffcb
```

Verify it:

```powershell
.\scripts\verify_v4_adapter.ps1
```

The adapter is deployed and authorized as the covenant core router:

```text
Authorize tx: 0x0a94063770a2cac251f4e69f0e76a0918f34e6b01b688f59a2e48515af3aee2d
Core router:  0xE013Fc6b24d0b99a6da2068ACCCbc373Dc9F0500
```

Historical standalone demo transactions remain verifiable, but new covenant writes should now go through the V4 adapter path. The old standalone demo router is no longer authorized for new core writes.

```powershell
.\scripts\verify_v4_adapter.ps1
```

Initialized V4 pool:

```text
Pool ID:       0x78c7833d96d8afe422a16dd85cfa9062650fd078c0bdad7ac8b0cd4025494ef5
Initialize tx: 0x10140e80edcbf28969e17c3f103789a659d725cf64466a4578f84ae91ec2ba3a
PoolManager:   0x360E68faCcca8cA495c1B759Fd9EEe466db9FB32
Hook:          0xE013Fc6b24d0b99a6da2068ACCCbc373Dc9F0500
Slot0:         sqrtPriceX96=79228162514264337593543950336, tick=0, fee=3000
```

Verify it:

```powershell
.\scripts\verify_v4_pool.ps1
npm.cmd run demo:healthcheck
```

The current MVP deployment path is:

1. Deploy `CovenantVault`.
2. Deploy `LiquidityCovenantHook`.
3. Set the Hook as the vault's authorized hook.
4. Deploy mock tokens or use existing X Layer tokens.
5. Route covenant-aware liquidity through the covenant router.
6. Capture explorer links for Hook, Vault, covenant creation, early exit, and vault funding.

The production V4 integration path is:

1. Use the deployed `LiquidityCovenantV4Hook` address with permission bits `0x0500`.
2. Keep `LiquidityCovenantHook.setRouter(adapter)` pointed at the V4 adapter.
3. Use the initialized V4 pool through the official `PoolManager`.
4. Pass covenant metadata through `hookData` during V4 liquidity modification.
5. Settle early-exit penalties with V4 custom accounting instead of the current Vault pull model before real user funds.

Helper scripts:

```powershell
# Check deployer balance
.\scripts\check_xlayer_balance.ps1 -Address 0xYourAddress

# Deploy MVP contracts with a burner wallet
$env:PRIVATE_KEY="0x..."
.\scripts\deploy_xlayer.ps1
```

Use a fresh burner wallet. Do not put your main wallet private key in `.env`.

## Demo Script

The shortest successful demo:

1. Add flexible liquidity.
2. Add committed liquidity.
3. Show the Pool Passport score rising.
4. Exit committed liquidity early.
5. Show `CovenantBroken`, vault balance increase, and score drop.
6. Add another committed position and mature it.
7. Show `CovenantCompleted` and score recovery.

## Risk Disclosure

Liquidity Covenant Hook is a hackathon prototype. It is not a complete anti-rug system, not financial advice, and not a guarantee that a token is safe. It only makes specific LP commitment behavior visible and enforceable.

## Docs

- [Whitepaper](liquidity_covenant_whitepaper.md)
- [Architecture](docs/architecture.md)
- [Demo Script](docs/demo-script.md)
- [Risk Analysis](docs/risk-analysis.md)
- [Deployment Notes](docs/deployment.md)
- [Champion Submission Notes](docs/champion-submission.md)
