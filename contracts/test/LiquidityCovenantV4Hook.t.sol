// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseHook} from "@uniswap/v4-periphery/src/utils/BaseHook.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {BalanceDelta, BalanceDeltaLibrary, toBalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";

import {ILiquidityCovenantHook} from "../src/interfaces/ILiquidityCovenantHook.sol";
import {LiquidityCovenantV4Hook} from "../src/v4/LiquidityCovenantV4Hook.sol";

contract MockCovenantCore is ILiquidityCovenantHook {
    bytes32 public nextCovenantId = keccak256("NEXT_COVENANT");

    bytes32 public lastPoolId;
    address public lastLp;
    address public lastToken0;
    address public lastToken1;
    uint128 public lastLiquidity;
    uint256 public lastAmount0;
    uint256 public lastAmount1;
    uint32 public lastCommitmentBlocks;
    bytes32 public lastSalt;

    bytes32 public lastClosedCovenantId;
    uint128 public lastLiquidityRemoved;

    function openCovenant(
        bytes32 poolId,
        address lp,
        address token0,
        address token1,
        uint128 liquidity,
        uint256 amount0,
        uint256 amount1,
        uint32 commitmentBlocks,
        bytes32 salt
    ) external returns (bytes32 covenantId) {
        lastPoolId = poolId;
        lastLp = lp;
        lastToken0 = token0;
        lastToken1 = token1;
        lastLiquidity = liquidity;
        lastAmount0 = amount0;
        lastAmount1 = amount1;
        lastCommitmentBlocks = commitmentBlocks;
        lastSalt = salt;
        return nextCovenantId;
    }

    function closeCovenant(
        bytes32 covenantId,
        address lp,
        uint128 liquidityToRemove,
        uint256 amount0Returned,
        uint256 amount1Returned
    ) external returns (uint256 fee0, uint256 fee1) {
        lastClosedCovenantId = covenantId;
        lastLp = lp;
        lastLiquidityRemoved = liquidityToRemove;
        lastAmount0 = amount0Returned;
        lastAmount1 = amount1Returned;
        return (7, 9);
    }

    function poolScore(bytes32) external pure returns (uint256) {
        return 0;
    }
}

contract TestableLiquidityCovenantV4Hook is LiquidityCovenantV4Hook {
    constructor(IPoolManager manager, ILiquidityCovenantHook core) LiquidityCovenantV4Hook(manager, core) {}

    function validateHookAddress(BaseHook) internal pure override {}
}

contract LiquidityCovenantV4HookTest {
    using PoolIdLibrary for PoolKey;

    function testAfterAddLiquidityOpensCoreCovenant() public {
        MockCovenantCore core = new MockCovenantCore();
        TestableLiquidityCovenantV4Hook hook =
            new TestableLiquidityCovenantV4Hook(IPoolManager(address(this)), core);

        PoolKey memory key = _poolKey(hook);
        ModifyLiquidityParams memory params =
            ModifyLiquidityParams({tickLower: -60, tickUpper: 60, liquidityDelta: 1_234, salt: keccak256("POSITION")});
        bytes memory hookData = abi.encode(
            LiquidityCovenantV4Hook.CovenantHookData({
                lp: address(0xBEEF),
                commitmentBlocks: 50,
                salt: bytes32(0),
                covenantId: bytes32(0)
            })
        );

        (bytes4 selector, BalanceDelta hookDelta) = hook.afterAddLiquidity(
            address(this), key, params, toBalanceDelta(-100, -200), BalanceDeltaLibrary.ZERO_DELTA, hookData
        );

        assert(selector == BaseHook.afterAddLiquidity.selector);
        assert(BalanceDelta.unwrap(hookDelta) == 0);
        assert(core.lastPoolId() == PoolId.unwrap(key.toId()));
        assert(core.lastLp() == address(0xBEEF));
        assert(core.lastToken0() == Currency.unwrap(key.currency0));
        assert(core.lastToken1() == Currency.unwrap(key.currency1));
        assert(core.lastLiquidity() == 1_234);
        assert(core.lastAmount0() == 100);
        assert(core.lastAmount1() == 200);
        assert(core.lastCommitmentBlocks() == 50);
        assert(core.lastSalt() == params.salt);
    }

    function testAfterRemoveLiquidityClosesCoreCovenantWithV4DeltaAmounts() public {
        MockCovenantCore core = new MockCovenantCore();
        TestableLiquidityCovenantV4Hook hook =
            new TestableLiquidityCovenantV4Hook(IPoolManager(address(this)), core);

        PoolKey memory key = _poolKey(hook);
        bytes32 covenantId = keccak256("COVENANT_TO_CLOSE");
        ModifyLiquidityParams memory params =
            ModifyLiquidityParams({tickLower: -60, tickUpper: 60, liquidityDelta: -555, salt: keccak256("POSITION")});
        bytes memory hookData = abi.encode(
            LiquidityCovenantV4Hook.CovenantHookData({
                lp: address(0xCAFE),
                commitmentBlocks: 0,
                salt: bytes32(0),
                covenantId: covenantId
            })
        );

        (bytes4 selector, BalanceDelta hookDelta) = hook.afterRemoveLiquidity(
            address(this), key, params, toBalanceDelta(333, 444), BalanceDeltaLibrary.ZERO_DELTA, hookData
        );

        assert(selector == BaseHook.afterRemoveLiquidity.selector);
        assert(BalanceDelta.unwrap(hookDelta) == 0);
        assert(core.lastClosedCovenantId() == covenantId);
        assert(core.lastPoolId() == bytes32(0));
        assert(core.lastLp() == address(0xCAFE));
        assert(core.lastLiquidityRemoved() == 555);
        assert(core.lastAmount0() == 333);
        assert(core.lastAmount1() == 444);
    }

    function _poolKey(TestableLiquidityCovenantV4Hook hook) private pure returns (PoolKey memory) {
        return PoolKey({
            currency0: Currency.wrap(address(0x1000)),
            currency1: Currency.wrap(address(0x2000)),
            fee: 3_000,
            tickSpacing: 60,
            hooks: IHooks(address(hook))
        });
    }
}
