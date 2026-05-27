// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ILiquidityCovenantHook} from "../interfaces/ILiquidityCovenantHook.sol";

contract CovenantLiquidityRouter {
    ILiquidityCovenantHook public immutable hook;

    event DemoLiquidityAdded(bytes32 indexed covenantId, address indexed lp, bytes32 indexed poolId, bool committed);
    event DemoLiquidityRemoved(bytes32 indexed covenantId, address indexed lp, uint256 fee0, uint256 fee1);

    constructor(address covenantHook) {
        hook = ILiquidityCovenantHook(covenantHook);
    }

    function addFlexibleLiquidity(
        bytes32 poolId,
        address token0,
        address token1,
        uint128 liquidity,
        uint256 amount0,
        uint256 amount1,
        bytes32 salt
    ) external returns (bytes32 covenantId) {
        covenantId = hook.openCovenant(poolId, msg.sender, token0, token1, liquidity, amount0, amount1, 0, salt);
        emit DemoLiquidityAdded(covenantId, msg.sender, poolId, false);
    }

    function addCommittedLiquidity(
        bytes32 poolId,
        address token0,
        address token1,
        uint128 liquidity,
        uint256 amount0,
        uint256 amount1,
        uint32 commitmentBlocks,
        bytes32 salt
    ) external returns (bytes32 covenantId) {
        covenantId = hook.openCovenant(
            poolId,
            msg.sender,
            token0,
            token1,
            liquidity,
            amount0,
            amount1,
            commitmentBlocks,
            salt
        );
        emit DemoLiquidityAdded(covenantId, msg.sender, poolId, true);
    }

    function removeLiquidity(
        bytes32 covenantId,
        uint128 liquidityToRemove,
        uint256 amount0Returned,
        uint256 amount1Returned
    ) external returns (uint256 fee0, uint256 fee1) {
        (fee0, fee1) = hook.closeCovenant(covenantId, msg.sender, liquidityToRemove, amount0Returned, amount1Returned);
        emit DemoLiquidityRemoved(covenantId, msg.sender, fee0, fee1);
    }
}
