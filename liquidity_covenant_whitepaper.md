# Liquidity Covenant Hook Whitepaper

**Rug-Resistant Launch Pools for Uniswap V4 on X Layer**

Version: v0.2  
Date: 2026-05-27

---

## 0. Core Counterargument

Liquidity Covenant Hook cannot make a pool fully rug-proof.

Any project that claims to eliminate rug risk is overstating the mechanism. A Hook can constrain and price specific liquidity behavior, but it cannot guarantee token quality, team honesty, oracle safety, market demand, or off-chain accountability.

The correct positioning is narrower and stronger:

> Liquidity Covenant Hook turns early LP behavior into an enforceable, visible, on-chain commitment layer for Uniswap V4 launch pools.

It does not remove all risk. It makes liquidity trust programmable, measurable, and easier to evaluate before a trader interacts with a new pool.

---

## 1. Executive Summary

Liquidity Covenant Hook is a Uniswap V4 Hook project for X Layer that introduces commitment-aware liquidity for newly launched pools. The current hackathon implementation includes a live covenant core, vault, historical covenant event trail, an official Uniswap V4 `BaseHook` adapter deployed at permission bits `0x0500`, and an initialized V4 pool through the official X Layer `PoolManager`.

When an LP adds liquidity, they can choose a covenant mode:

1. **Flexible LP**
   - Can remove liquidity at any time.
   - Receives normal pool treatment.
   - Does not improve the pool's covenant score.

2. **Committed LP**
   - Commits liquidity for a selected duration.
   - Early withdrawal triggers an exit fee.
   - Mature withdrawal exits without penalty.
   - Completed commitments improve the pool's credibility score.

The Hook records liquidity promises, detects early withdrawals, routes penalties into a Covenant Vault, and emits verifiable events that can power a Pool Passport frontend.

The target production result is a new launch-pool primitive:

> A V4 pool where liquidity behavior is not hidden behind promises, screenshots, or off-chain trust. It is enforced and scored directly through the Hook lifecycle.

---

## 2. One-Line Description

**Liquidity Covenant Hook adds time-based liquidity commitments, early-exit penalties, and pool credibility scoring to Uniswap V4 launch pools on X Layer.**

---

## 3. Why This Exists

New token pools have a trust problem.

Traders often ask the same questions before buying:

- Is liquidity real?
- Can the initial LP remove liquidity immediately?
- Has the pool had abnormal early exits?
- Are long-term LPs still supporting the pool?
- Is this pool safer than another pool with similar volume?

Current solutions are fragmented:

- Manual liquidity locks are often external to the swap venue.
- Lock status can be hard for traders to inspect.
- LP behavior is not always translated into an easy pool-level signal.
- Launchpads and token teams rely heavily on social trust.
- Traders see price and volume, but not liquidity commitment quality.

Uniswap V4 Hooks make it possible to move this logic into the pool lifecycle itself.

---

## 4. Product Thesis

Liquidity is not only capital. It is a commitment signal.

In early-stage pools, liquidity that can disappear instantly is meaningfully different from liquidity that has committed to remain for a period of time. Today, most AMM interfaces show liquidity as a number, but they do not show how reliable that liquidity is.

Liquidity Covenant Hook separates these two ideas:

- **Liquidity amount**: how much capital is in the pool.
- **Liquidity credibility**: how much of that capital is behaviorally committed.

This creates a pool-level reputation layer that is native to Uniswap V4.

---

## 5. What The Hook Does

The Hook adds three primitives:

### 5.1 Liquidity Covenant

An LP can add liquidity with a commitment duration.

Example covenant options:

| Mode | Duration | Early Exit |
|---|---:|---|
| Flexible | 0 blocks | No penalty |
| Bronze Covenant | 7 days | Exit fee |
| Silver Covenant | 30 days | Exit fee |
| Gold Covenant | 90 days | Exit fee |

For the hackathon MVP, the project should use block-based durations instead of calendar durations to simplify implementation and testing.

### 5.2 Early Exit Fee

If a committed LP removes liquidity before the covenant expires, the Hook calculates an early exit fee.

The fee can be routed to:

- Covenant Vault
- Loyal LP reward pool
- Protocol treasury
- Burn address

For MVP, route the fee into `CovenantVault` and expose the balance on the frontend.

### 5.3 Pool Passport

The Hook emits events that allow the frontend to display a pool credibility profile:

- committed liquidity ratio
- completed covenant count
- early exit count
- total exit fees collected
- current covenant score
- last covenant events

This becomes the pool's on-chain reputation passport.

---

## 6. User Roles

### 6.1 Token Launcher

Creates a launch pool with Liquidity Covenant Hook enabled.

The launcher can seed initial liquidity as committed liquidity to signal long-term intent.

### 6.2 LP

Adds liquidity in one of two modes:

- flexible liquidity
- committed liquidity

Committed LPs accept early-exit penalties in exchange for stronger credibility signaling and potential reward share in later versions.

### 6.3 Trader

Before swapping, traders can inspect the pool's Passport:

- how much liquidity is committed
- whether early exits happened
- whether the pool's score is improving or deteriorating

This makes liquidity quality visible before trade execution.

### 6.4 Indexers and Wallets

Wallets, dashboards, and aggregators can use Hook events to label pools:

- high commitment
- recent covenant breach
- low committed liquidity
- mature pool
- risky launch pool

---

## 7. Hook Lifecycle

The core mechanism is implemented through the Uniswap V4 liquidity lifecycle.

### 7.1 `beforeAddLiquidity`

Responsibilities:

- read covenant settings from `hookData`
- validate covenant mode
- validate minimum duration
- validate caller route if using a trusted LP router
- prepare commitment metadata

### 7.2 `afterAddLiquidity`

Responsibilities:

- record LP position commitment
- store committed liquidity amount
- store unlock block
- update pool covenant statistics
- emit `CovenantCreated`

### 7.3 `beforeRemoveLiquidity`

Responsibilities:

- identify the position being reduced
- check whether the position is committed
- check whether the covenant has matured
- estimate early exit penalty when relevant

### 7.4 `afterRemoveLiquidity`

Responsibilities:

- apply or settle early exit fee
- update committed liquidity amount
- update pool score inputs
- emit `CovenantCompleted` or `CovenantBroken`
- transfer penalties to `CovenantVault`

### 7.5 Optional `afterSwap`

For MVP, `afterSwap` is optional.

If included, it can emit lightweight trade-quality events used by the Pool Passport:

- volume
- price impact proxy
- fee generated
- last active block

Do not make swap logic the core MVP. The project wins by making liquidity commitment visible and enforceable.

---

## 8. MVP Scope

The MVP should stay narrow.

Required:

- One Uniswap V4 pool on X Layer.
- One Hook contract.
- One Covenant Vault contract.
- One custom LP router or trusted position flow.
- Two mock ERC20 tokens.
- Add liquidity as Flexible LP.
- Add liquidity as Committed LP.
- Remove committed liquidity before maturity and trigger penalty.
- Remove committed liquidity after maturity without penalty.
- Emit all core events.
- Frontend Pool Passport page.
- README with risk disclosure.
- Demo video.

Not required:

- Multi-pool production support.
- Complex LP reward distribution.
- Full anti-rug guarantees.
- External oracle.
- Dynamic fee model.
- Permissionless launchpad UI.
- Production security claims.

---

## 9. Smart Contract Architecture

```text
contracts/
  src/
    LiquidityCovenantHook.sol
    CovenantVault.sol
    MockERC20.sol
    libraries/
      CovenantMath.sol
      PoolScoreMath.sol
    interfaces/
      ILiquidityCovenantHook.sol
      ICovenantVault.sol
    routers/
      CovenantLiquidityRouter.sol
```

### 9.1 `LiquidityCovenantHook.sol`

Main Uniswap V4 Hook.

Responsibilities:

- records LP covenant metadata
- detects early exits
- calculates exit fees
- updates pool-level covenant statistics
- emits pool passport events

### 9.2 `CovenantVault.sol`

Stores early exit fees.

Responsibilities:

- receives penalties
- records pool-level balances
- exposes vault status
- supports future loyal LP reward distribution

### 9.3 `CovenantLiquidityRouter.sol`

Trusted MVP router for covenant-aware liquidity actions.

This is important because Hook callbacks often see the router or position manager as sender, not necessarily the end LP. The MVP should avoid ambiguous identity handling by using a controlled router that passes canonical LP and covenant data through `hookData`.

### 9.4 `CovenantMath.sol`

Calculates early exit fees.

### 9.5 `PoolScoreMath.sol`

Calculates the pool credibility score.

---

## 10. Core Data Structures

### 10.1 Covenant Config

```solidity
struct CovenantConfig {
    bool enabled;
    uint32 minCommitmentBlocks;
    uint32 maxCommitmentBlocks;
    uint16 baseExitFeeBps;
    uint16 maxExitFeeBps;
    uint16 loyalLpShareBps;
}
```

### 10.2 LP Covenant

```solidity
struct LPCovenant {
    address lp;
    PoolId poolId;
    bytes32 positionKey;
    uint128 committedLiquidity;
    uint256 createdBlock;
    uint256 unlockBlock;
    uint16 exitFeeBps;
    bool active;
}
```

### 10.3 Pool Covenant Stats

```solidity
struct PoolCovenantStats {
    uint256 totalCommittedLiquidity;
    uint256 activeCommittedLiquidity;
    uint256 completedCovenants;
    uint256 brokenCovenants;
    uint256 totalExitFeesCollected;
    uint256 lastScore;
}
```

---

## 11. Early Exit Fee Model

MVP uses a simple linear penalty.

```text
remainingBlocks = unlockBlock - currentBlock
totalBlocks = unlockBlock - createdBlock
remainingRatioBps = remainingBlocks * 10_000 / totalBlocks

exitFeeBps = baseExitFeeBps + remainingRatioBps * penaltyMultiplierBps / 10_000
exitFeeBps = min(exitFeeBps, maxExitFeeBps)
```

Simpler MVP default:

| Parameter | Suggested Value |
|---|---:|
| Minimum commitment | 20 blocks |
| Demo commitment | 50 blocks |
| Base exit fee | 100 bps |
| Max exit fee | 500 bps |
| Flexible LP fee | 0 bps |

For the hackathon demo, the fee does not need to be economically perfect. It must be transparent, bounded, and easy to verify.

---

## 12. Pool Passport Score

The Pool Passport score is not a price prediction. It is a liquidity behavior score.

Suggested MVP score:

```text
score = 50
score += committedLiquidityRatioBps / 250
score += min(completedCovenants * 3, 15)
score -= min(brokenCovenants * 10, 40)
score = clamp(score, 0, 100)
```

Displayed labels:

| Score | Label |
|---:|---|
| 80-100 | Strong Covenant |
| 60-79 | Healthy |
| 40-59 | Watch |
| 0-39 | High Exit Risk |

This score should be described as a demo scoring model, not a guarantee of safety.

---

## 13. Events

Events are central to the project because they make behavior verifiable.

### 13.1 CovenantCreated

```solidity
event CovenantCreated(
    bytes32 indexed covenantId,
    address indexed lp,
    PoolId indexed poolId,
    bytes32 positionKey,
    uint128 committedLiquidity,
    uint256 unlockBlock,
    uint16 exitFeeBps
);
```

### 13.2 CovenantCompleted

```solidity
event CovenantCompleted(
    bytes32 indexed covenantId,
    address indexed lp,
    PoolId indexed poolId,
    uint128 liquidityRemoved,
    uint256 completedBlock
);
```

### 13.3 CovenantBroken

```solidity
event CovenantBroken(
    bytes32 indexed covenantId,
    address indexed lp,
    PoolId indexed poolId,
    uint128 liquidityRemoved,
    uint256 exitFeeAmount0,
    uint256 exitFeeAmount1,
    uint256 brokenBlock
);
```

### 13.4 PoolPassportUpdated

```solidity
event PoolPassportUpdated(
    PoolId indexed poolId,
    uint256 activeCommittedLiquidity,
    uint256 completedCovenants,
    uint256 brokenCovenants,
    uint256 totalExitFeesCollected,
    uint256 score
);
```

### 13.5 CovenantVaultFunded

```solidity
event CovenantVaultFunded(
    PoolId indexed poolId,
    address indexed payer,
    uint256 amount0,
    uint256 amount1
);
```

---

## 14. Frontend Experience

The first screen should be the actual product, not a landing page.

### 14.1 Pool Passport Panel

Shows:

- pool address
- Hook address
- active committed liquidity
- flexible liquidity
- completed covenants
- broken covenants
- vault balance
- credibility score
- latest covenant events

### 14.2 LP Action Panel

Controls:

- add flexible liquidity
- add committed liquidity
- choose commitment blocks
- preview early exit fee
- remove liquidity

### 14.3 Demo Timeline

Shows:

1. Flexible LP added.
2. Committed LP added.
3. Trader swap executes normally.
4. Committed LP exits early.
5. Covenant fee enters vault.
6. Pool score updates.
7. Explorer links verify events.

---

## 15. Demo Script

Target length: 90-150 seconds.

### 0:00-0:15 Problem

New token pools do not only need liquidity. They need credible liquidity.

Traders can see TVL, but they usually cannot tell whether that liquidity is committed or ready to disappear.

### 0:15-0:35 Solution

Liquidity Covenant Hook adds commitment-aware liquidity for Uniswap V4 pools on X Layer.

LPs can choose a commitment period. In the current demo, the covenant contracts apply the penalty and update the pool's on-chain credibility score. The V4 adapter and initialized PoolManager pool prove the native Hook path; production hardening moves penalty settlement into V4 custom accounting.

### 0:35-1:20 Demo

Show:

- add committed liquidity
- display unlock block
- remove before maturity
- `CovenantBroken` event
- vault balance increases
- pool score drops
- explorer verification

### 1:20-1:45 Hook Lifecycle

The mechanism is native to the V4 liquidity lifecycle.

`afterAddLiquidity` records the covenant.  
`afterRemoveLiquidity` detects early exits and updates the Pool Passport.

### 1:45-2:10 Close

This is not a claim that a pool is risk-free.

It is a new launch-pool primitive: liquidity commitments, penalties, and reputation made visible through Uniswap V4 Hooks.

---

## 16. Market Value

Liquidity Covenant Hook is most relevant for:

- meme token launches
- community token launches
- creator tokens
- AI agent tokens
- gaming assets
- launchpad pools
- early-stage X Layer ecosystem tokens

The commercial value is not only swap fee capture. It is pool trust infrastructure.

Potential customers:

- launchpads
- wallets
- DEX frontends
- token teams
- analytics dashboards
- retail trader safety tools

Potential business models:

- launch pool setup fee
- protocol share of early exit fees
- premium Pool Passport analytics
- launchpad integration
- white-label Hook deployment

---

## 17. Why This Can Win a Hackathon

The project has a clear technical and narrative shape:

- It uses Uniswap V4 Hook lifecycle directly.
- It is not just another dynamic fee Hook.
- It targets a visible crypto pain point: unreliable launch liquidity.
- It produces strong on-chain evidence through events.
- The demo is easy to understand.
- The MVP can be scoped to a single pool.
- The Pool Passport UI gives judges a tangible product surface.

The winning argument is not "we prevent all rugs."

The winning argument is:

> V4 Hooks can turn liquidity promises into enforceable pool behavior.

---

## 18. Risks and Limitations

### 18.1 Not Fully Rug-Proof

The Hook does not guarantee token safety, team honesty, or future price performance.

### 18.2 Identity and Position Tracking

The MVP should use a trusted liquidity router or controlled position flow. Hook callbacks may not directly expose the final LP identity in every route.

### 18.3 Fee Settlement Complexity

Applying exit fees around liquidity removal must be implemented carefully with V4 accounting rules. If full custom settlement is too risky for the hackathon timeline, the MVP can implement a covenant escrow wrapper where committed LP liquidity is managed through the router.

### 18.4 Score Is Not Financial Advice

The Pool Passport score is a behavior signal, not an investment rating.

### 18.5 Admin Risk

If the owner can update parameters, all parameter changes must emit events and be disclosed in the README.

---

## 19. MVP Success Criteria

The project is successful if it can show:

- deployed standalone covenant contract
- deployed Covenant Vault
- deployed V4 `BaseHook` adapter
- initialized V4 pool on X Layer
- committed liquidity creation
- early exit penalty
- matured exit without penalty
- pool passport score update
- explorer-visible events
- frontend demo
- README risk disclosure
- short demo video

---

## 20. Roadmap

### MVP

- single pool
- fixed covenant durations
- fixed early exit fee
- basic Pool Passport score
- Covenant Vault
- demo frontend

### V1

- multiple covenant tiers
- loyal LP reward distribution
- dynamic exit fee curve
- launchpad integration
- indexed historical Passport events

### V2

- wallet risk labels
- aggregator pool scoring
- LP reputation profile
- token-launch templates
- community governance over covenant parameters

---

## 21. Suggested Repository Structure

```text
liquidity-covenant-hook/
  README.md
  docs/
    whitepaper.md
    architecture.md
    demo-script.md
    risk-analysis.md
    deployment.md
  contracts/
    src/
      LiquidityCovenantHook.sol
      CovenantVault.sol
      MockERC20.sol
      libraries/
        CovenantMath.sol
        PoolScoreMath.sol
      interfaces/
        ILiquidityCovenantHook.sol
        ICovenantVault.sol
      routers/
        CovenantLiquidityRouter.sol
    test/
      LiquidityCovenantHook.t.sol
      CovenantVault.t.sol
      Integration.t.sol
    script/
      Deploy.s.sol
      CreatePool.s.sol
      DemoCovenant.s.sol
    foundry.toml
  frontend/
    app/
    components/
    lib/
    package.json
  deployments/
    xlayer.json
  media/
    screenshots/
```

---

## 22. Naming Options

Primary recommendation:

**Liquidity Covenant Hook**

Alternative names:

- CovenantPool
- LaunchCovenant
- LP Covenant Hook
- PoolTrust Hook
- Covenant Passport

Recommended tagline:

> Rug-resistant launch pools for Uniswap V4 on X Layer.

More precise technical tagline:

> Commitment-aware liquidity for Uniswap V4 launch pools.

---

## 23. Final Positioning

Liquidity Covenant Hook should not be pitched as a complete anti-rug solution.

It should be pitched as a new Uniswap V4 launch-pool primitive:

> LPs make liquidity commitments.  
> Early exits are penalized.  
> Pool credibility updates on-chain.  
> Traders can inspect liquidity behavior before swapping.

That is specific, demoable, and defensible.
