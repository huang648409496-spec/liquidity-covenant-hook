// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseHook} from "@uniswap/v4-periphery/src/utils/BaseHook.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {BalanceDelta, BalanceDeltaLibrary} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";

import {ILiquidityCovenantHook} from "../interfaces/ILiquidityCovenantHook.sol";

contract LiquidityCovenantV4Hook is BaseHook {
    using BalanceDeltaLibrary for BalanceDelta;
    using PoolIdLibrary for PoolKey;

    struct CovenantHookData {
        address lp;
        uint32 commitmentBlocks;
        bytes32 salt;
        bytes32 covenantId;
    }

    ILiquidityCovenantHook public immutable covenantCore;

    event V4CovenantOpened(
        bytes32 indexed covenantId,
        bytes32 indexed poolId,
        address indexed lp,
        uint128 liquidity,
        uint32 commitmentBlocks
    );
    event V4CovenantClosed(
        bytes32 indexed covenantId,
        bytes32 indexed poolId,
        address indexed lp,
        uint128 liquidityRemoved,
        uint256 fee0,
        uint256 fee1
    );

    error InvalidHookData();
    error InvalidLiquidityDelta();
    error LiquidityOverflow();
    error NativeCurrencyUnsupported();
    error ZeroAddress();

    constructor(IPoolManager manager, ILiquidityCovenantHook core) BaseHook(manager) {
        if (address(core) == address(0)) revert ZeroAddress();
        covenantCore = core;
    }

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions({
            beforeInitialize: false,
            afterInitialize: false,
            beforeAddLiquidity: false,
            afterAddLiquidity: true,
            beforeRemoveLiquidity: false,
            afterRemoveLiquidity: true,
            beforeSwap: false,
            afterSwap: false,
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: false,
            afterSwapReturnDelta: false,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    function _afterAddLiquidity(
        address,
        PoolKey calldata key,
        ModifyLiquidityParams calldata params,
        BalanceDelta delta,
        BalanceDelta,
        bytes calldata hookData
    ) internal override returns (bytes4, BalanceDelta) {
        CovenantHookData memory data = _decodeHookData(hookData);
        if (data.lp == address(0)) revert ZeroAddress();

        uint128 liquidity = _positiveLiquidity(params.liquidityDelta);
        bytes32 poolId = _poolId(key);
        (address token0, address token1) = _tokens(key);

        bytes32 covenantId = covenantCore.openCovenant(
            poolId,
            data.lp,
            token0,
            token1,
            liquidity,
            _absoluteAmount(delta.amount0()),
            _absoluteAmount(delta.amount1()),
            data.commitmentBlocks,
            data.salt == bytes32(0) ? params.salt : data.salt
        );

        emit V4CovenantOpened(covenantId, poolId, data.lp, liquidity, data.commitmentBlocks);
        return (BaseHook.afterAddLiquidity.selector, BalanceDeltaLibrary.ZERO_DELTA);
    }

    function _afterRemoveLiquidity(
        address,
        PoolKey calldata key,
        ModifyLiquidityParams calldata params,
        BalanceDelta delta,
        BalanceDelta,
        bytes calldata hookData
    ) internal override returns (bytes4, BalanceDelta) {
        CovenantHookData memory data = _decodeHookData(hookData);
        if (data.lp == address(0)) revert ZeroAddress();
        if (data.covenantId == bytes32(0)) revert InvalidHookData();

        uint128 liquidityRemoved = _negativeLiquidity(params.liquidityDelta);
        bytes32 poolId = _poolId(key);
        (uint256 fee0, uint256 fee1) = covenantCore.closeCovenant(
            data.covenantId,
            data.lp,
            liquidityRemoved,
            _positiveAmount(delta.amount0()),
            _positiveAmount(delta.amount1())
        );

        emit V4CovenantClosed(data.covenantId, poolId, data.lp, liquidityRemoved, fee0, fee1);
        return (BaseHook.afterRemoveLiquidity.selector, BalanceDeltaLibrary.ZERO_DELTA);
    }

    function _decodeHookData(bytes calldata hookData) private pure returns (CovenantHookData memory data) {
        if (hookData.length == 0) revert InvalidHookData();
        data = abi.decode(hookData, (CovenantHookData));
    }

    function _tokens(PoolKey calldata key) private pure returns (address token0, address token1) {
        token0 = Currency.unwrap(key.currency0);
        token1 = Currency.unwrap(key.currency1);
        if (token0 == address(0) || token1 == address(0)) revert NativeCurrencyUnsupported();
    }

    function _poolId(PoolKey calldata key) private pure returns (bytes32) {
        PoolId poolId = key.toId();
        return PoolId.unwrap(poolId);
    }

    function _positiveLiquidity(int256 liquidityDelta) private pure returns (uint128) {
        if (liquidityDelta <= 0) revert InvalidLiquidityDelta();
        // Safe because liquidityDelta is checked positive before conversion.
        // forge-lint: disable-next-line(unsafe-typecast)
        return _toUint128(uint256(liquidityDelta));
    }

    function _negativeLiquidity(int256 liquidityDelta) private pure returns (uint128) {
        if (liquidityDelta >= 0) revert InvalidLiquidityDelta();
        uint256 magnitude = uint256(-(liquidityDelta + 1)) + 1;
        return _toUint128(magnitude);
    }

    function _toUint128(uint256 value) private pure returns (uint128) {
        if (value > type(uint128).max) revert LiquidityOverflow();
        // Safe because value is explicitly bounded by uint128.max above.
        // forge-lint: disable-next-line(unsafe-typecast)
        return uint128(value);
    }

    function _absoluteAmount(int128 amount) private pure returns (uint256) {
        if (amount < 0) {
            // Safe because amount is widened to int256 before negation.
            // forge-lint: disable-next-line(unsafe-typecast)
            return uint256(-int256(amount));
        }
        // Safe because a non-negative int128 always fits in uint128 and uint256.
        // forge-lint: disable-next-line(unsafe-typecast)
        return uint256(uint128(amount));
    }

    function _positiveAmount(int128 amount) private pure returns (uint256) {
        if (amount <= 0) {
            return 0;
        }
        // Safe because a positive int128 always fits in uint128 and uint256.
        // forge-lint: disable-next-line(unsafe-typecast)
        return uint256(uint128(amount));
    }
}
