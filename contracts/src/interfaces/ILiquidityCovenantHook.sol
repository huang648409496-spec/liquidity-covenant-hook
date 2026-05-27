// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface ILiquidityCovenantHook {
    struct CovenantConfig {
        bool enabled;
        uint32 minCommitmentBlocks;
        uint32 maxCommitmentBlocks;
        uint16 baseExitFeeBps;
        uint16 maxExitFeeBps;
        uint16 loyalLpShareBps;
    }

    struct PoolCovenantStats {
        uint256 totalLiquidity;
        uint256 activeCommittedLiquidity;
        uint256 completedCovenants;
        uint256 brokenCovenants;
        uint256 totalExitFees0;
        uint256 totalExitFees1;
        uint256 lastScore;
    }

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
    ) external returns (bytes32 covenantId);

    function closeCovenant(
        bytes32 covenantId,
        address lp,
        uint128 liquidityToRemove,
        uint256 amount0Returned,
        uint256 amount1Returned
    ) external returns (uint256 fee0, uint256 fee1);

    function poolScore(bytes32 poolId) external view returns (uint256);
}
