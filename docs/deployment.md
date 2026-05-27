# Deployment Notes

## X Layer Mainnet

Chain ID: `196`

Official Uniswap v4 X Layer mainnet addresses are in:

```text
deployments/xlayer-mainnet.json
```

## Required Environment

```text
XLAYER_RPC_URL=
PRIVATE_KEY=
POOL_MANAGER=
POSITION_MANAGER=
STATE_VIEW=
PERMIT2=
```

## Deployment Checklist

### Current Standalone MVP

1. Deploy `CovenantVault`.
2. Deploy `LiquidityCovenantHook`.
3. Call `CovenantVault.setHook(hook)`.
4. Deploy or select token pair.
5. Add flexible liquidity through `CovenantLiquidityRouter`.
6. Add committed liquidity through `CovenantLiquidityRouter`.
7. Trigger an early exit.
8. Trigger or simulate a mature exit.
9. Record addresses and transaction hashes.

### Production V4 Integration

1. Deploy `LiquidityCovenantV4Hook` as the Uniswap V4 `BaseHook` adapter.
2. Create a V4 pool with Hook enabled.
3. Pass covenant metadata through `hookData`.
4. Replace demo return amounts with V4 liquidity accounting.
5. Verify Hook callbacks, fee settlement, and explorer events.

Current repo status:

- `contracts/src/v4/LiquidityCovenantV4Hook.sol` already implements the minimal `BaseHook` adapter.
- The adapter is deployed at an address whose low 14 bits match `0x0500`.
- `LiquidityCovenantHook.setRouter(adapter)` has been executed.
- A V4 pool has been initialized through the official X Layer `PoolManager`.

Deployed V4 adapter:

```text
adapter:   0xE013Fc6b24d0b99a6da2068ACCCbc373Dc9F0500
salt:      0x000000000000000000000000000000000000000000000000000000000000874e
flags:     0x0500
deploy tx: 0x06b86b8733707cef8e639ae7578aacd0fd38166f2f0cdb172c65743d6376ffcb
```

The deployed adapter has been authorized as the covenant core router:

```text
authorize tx: 0x0a94063770a2cac251f4e69f0e76a0918f34e6b01b688f59a2e48515af3aee2d
core router:  0xE013Fc6b24d0b99a6da2068ACCCbc373Dc9F0500
```

Historical standalone demo transactions remain verifiable, but new covenant writes should now go through the V4 adapter path. The old standalone demo router is no longer authorized for new core writes.

Initialized V4 pool:

```text
pool id:       0x78c7833d96d8afe422a16dd85cfa9062650fd078c0bdad7ac8b0cd4025494ef5
initialize tx: 0x10140e80edcbf28969e17c3f103789a659d725cf64466a4578f84ae91ec2ba3a
pool manager:  0x360E68faCcca8cA495c1B759Fd9EEe466db9FB32
hook:          0xE013Fc6b24d0b99a6da2068ACCCbc373Dc9F0500
slot0:         sqrtPriceX96=79228162514264337593543950336, tick=0, fee=3000
```

To verify:

```powershell
.\scripts\verify_v4_adapter.ps1
.\scripts\verify_v4_pool.ps1
npm.cmd run demo:healthcheck
```

Do not rerun `deploy_v4_adapter.ps1` after deployment. If router authorization needs to be refreshed, use:

```powershell
.\scripts\authorize_v4_adapter.ps1
```

## Testnet Note

The project should not assume official Uniswap v4 contracts exist on every X Layer testnet. If the target testnet lacks official v4 deployments, deploy the v4 stack or use X Layer mainnet with small funds.
