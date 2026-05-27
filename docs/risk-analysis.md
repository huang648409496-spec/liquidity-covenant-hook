# Risk Analysis

## Strongest Objection

The Hook does not make a token rug-proof.

That objection is correct. The Hook only handles measurable LP commitment behavior. Token contracts, team behavior, admin keys, market manipulation, and social deception remain outside the mechanism.

## Risks

### False Safety Signal

Users may overtrust a high Pool Passport score.

Mitigation:

- label it as liquidity behavior only
- show raw stats next to the score
- disclose limitations in README and UI copy

### Identity Ambiguity

Hook callbacks may see a router or position manager rather than the end LP.

Mitigation:

- use a trusted covenant router in MVP
- pass LP identity through `hookData`
- emit canonical LP address in all events

### Penalty Accounting

Withholding penalty amounts during liquidity withdrawal must be integrated carefully with v4 accounting.

Mitigation:

- keep MVP fee routing explicit
- use a router-controlled demo flow
- the current `BaseHook` adapter derives returned amounts from V4 balance deltas
- production version should use proper custom accounting to withhold penalties from settlement

### Hook Address Permissions

Uniswap V4 hook permissions are encoded in the hook contract address.

Mitigation:

- deploy `LiquidityCovenantV4Hook` with HookMiner or CREATE2
- require low 14 bits `0x0500`
- verify permissions before pool creation

### Admin Risk

Owner-controlled parameters can be abused.

Mitigation:

- emit events on parameter changes
- bound all config values
- publish owner address
- add timelock in later versions

### Small Pool Abuse

Tiny pools can produce misleading scores.

Mitigation:

- show active committed liquidity amount
- add minimum liquidity gates in V1
- avoid universal safety labels
