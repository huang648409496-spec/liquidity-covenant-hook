// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ICovenantVault} from "./interfaces/ICovenantVault.sol";
import {ILiquidityCovenantHook} from "./interfaces/ILiquidityCovenantHook.sol";
import {CovenantMath} from "./libraries/CovenantMath.sol";
import {PoolScoreMath} from "./libraries/PoolScoreMath.sol";

contract LiquidityCovenantHook is ILiquidityCovenantHook {
    struct LPCovenant {
        address lp;
        bytes32 poolId;
        address token0;
        address token1;
        bytes32 positionKey;
        uint128 committedLiquidity;
        uint128 activeLiquidity;
        uint256 amount0;
        uint256 amount1;
        uint256 createdBlock;
        uint256 unlockBlock;
        uint16 exitFeeBps;
        bool active;
        bool flexible;
    }

    address public owner;
    address public router;
    ICovenantVault public immutable vault;

    CovenantConfig public defaultConfig = CovenantConfig({
        enabled: true,
        minCommitmentBlocks: 20,
        maxCommitmentBlocks: 250_000,
        baseExitFeeBps: 100,
        maxExitFeeBps: 500,
        loyalLpShareBps: 0
    });

    mapping(bytes32 poolId => bool configured) public hasPoolConfig;
    mapping(bytes32 poolId => CovenantConfig config) public poolConfigs;
    mapping(bytes32 covenantId => LPCovenant covenant) public covenants;
    mapping(bytes32 poolId => PoolCovenantStats stats) private poolStats;

    event OwnerUpdated(address indexed oldOwner, address indexed newOwner);
    event RouterUpdated(address indexed oldRouter, address indexed newRouter);
    event PoolConfigUpdated(bytes32 indexed poolId, CovenantConfig config);
    event CovenantCreated(
        bytes32 indexed covenantId,
        address indexed lp,
        bytes32 indexed poolId,
        bytes32 positionKey,
        uint128 committedLiquidity,
        uint256 unlockBlock,
        uint16 exitFeeBps
    );
    event FlexibleLiquidityAdded(
        bytes32 indexed covenantId,
        address indexed lp,
        bytes32 indexed poolId,
        uint128 liquidity
    );
    event CovenantCompleted(
        bytes32 indexed covenantId,
        address indexed lp,
        bytes32 indexed poolId,
        uint128 liquidityRemoved,
        uint256 completedBlock
    );
    event CovenantBroken(
        bytes32 indexed covenantId,
        address indexed lp,
        bytes32 indexed poolId,
        uint128 liquidityRemoved,
        uint256 exitFeeAmount0,
        uint256 exitFeeAmount1,
        uint256 brokenBlock
    );
    event PoolPassportUpdated(
        bytes32 indexed poolId,
        uint256 totalLiquidity,
        uint256 activeCommittedLiquidity,
        uint256 completedCovenants,
        uint256 brokenCovenants,
        uint256 totalExitFees0,
        uint256 totalExitFees1,
        uint256 score
    );

    error NotOwner();
    error NotRouter();
    error ZeroAddress();
    error PoolDisabled();
    error InvalidCommitment();
    error InvalidLiquidity();
    error UnknownCovenant();
    error NotCovenantOwner();
    error ExcessiveRemoval();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier onlyRouter() {
        if (msg.sender != router) revert NotRouter();
        _;
    }

    constructor(address covenantVault, address initialOwner) {
        if (covenantVault == address(0)) revert ZeroAddress();
        vault = ICovenantVault(covenantVault);
        owner = initialOwner == address(0) ? msg.sender : initialOwner;
    }

    function setOwner(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert ZeroAddress();
        emit OwnerUpdated(owner, newOwner);
        owner = newOwner;
    }

    function setRouter(address newRouter) external onlyOwner {
        if (newRouter == address(0)) revert ZeroAddress();
        emit RouterUpdated(router, newRouter);
        router = newRouter;
    }

    function setPoolConfig(bytes32 poolId, CovenantConfig calldata config) external onlyOwner {
        if (config.maxExitFeeBps > 2_000 || config.baseExitFeeBps > config.maxExitFeeBps) {
            revert InvalidCommitment();
        }
        if (config.minCommitmentBlocks > config.maxCommitmentBlocks) {
            revert InvalidCommitment();
        }

        hasPoolConfig[poolId] = true;
        poolConfigs[poolId] = config;
        emit PoolConfigUpdated(poolId, config);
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
    ) external onlyRouter returns (bytes32 covenantId) {
        if (lp == address(0) || token0 == address(0) || token1 == address(0)) revert ZeroAddress();
        if (liquidity == 0) revert InvalidLiquidity();

        CovenantConfig memory config = _configFor(poolId);
        if (!config.enabled) revert PoolDisabled();

        bool flexible = commitmentBlocks == 0;
        if (!flexible) {
            if (commitmentBlocks < config.minCommitmentBlocks || commitmentBlocks > config.maxCommitmentBlocks) {
                revert InvalidCommitment();
            }
        }

        covenantId = keccak256(abi.encode(poolId, lp, salt, block.number, liquidity));
        bytes32 positionKey = keccak256(abi.encode(lp, poolId, salt));
        uint256 unlockBlock = flexible ? block.number : block.number + commitmentBlocks;
        uint16 exitFeeBps = flexible ? 0 : config.maxExitFeeBps;

        covenants[covenantId] = LPCovenant({
            lp: lp,
            poolId: poolId,
            token0: token0,
            token1: token1,
            positionKey: positionKey,
            committedLiquidity: liquidity,
            activeLiquidity: liquidity,
            amount0: amount0,
            amount1: amount1,
            createdBlock: block.number,
            unlockBlock: unlockBlock,
            exitFeeBps: exitFeeBps,
            active: true,
            flexible: flexible
        });

        PoolCovenantStats storage stats = poolStats[poolId];
        stats.totalLiquidity += liquidity;
        if (!flexible) {
            stats.activeCommittedLiquidity += liquidity;
            emit CovenantCreated(covenantId, lp, poolId, positionKey, liquidity, unlockBlock, exitFeeBps);
        } else {
            emit FlexibleLiquidityAdded(covenantId, lp, poolId, liquidity);
        }

        _updateScore(poolId);
    }

    function previewClose(
        bytes32 covenantId,
        uint128 liquidityToRemove,
        uint256 amount0Returned,
        uint256 amount1Returned
    ) external view returns (bool early, uint16 feeBps, uint256 fee0, uint256 fee1) {
        LPCovenant memory covenant = covenants[covenantId];
        if (!covenant.active) revert UnknownCovenant();
        if (liquidityToRemove == 0 || liquidityToRemove > covenant.activeLiquidity) revert ExcessiveRemoval();

        early = !covenant.flexible && block.number < covenant.unlockBlock;
        if (early) {
            CovenantConfig memory config = _configFor(covenant.poolId);
            feeBps = CovenantMath.currentExitFeeBps(
                covenant.createdBlock,
                covenant.unlockBlock,
                block.number,
                config.baseExitFeeBps,
                config.maxExitFeeBps
            );
            fee0 = CovenantMath.penalty(amount0Returned, feeBps);
            fee1 = CovenantMath.penalty(amount1Returned, feeBps);
        }
    }

    function closeCovenant(
        bytes32 covenantId,
        address lp,
        uint128 liquidityToRemove,
        uint256 amount0Returned,
        uint256 amount1Returned
    ) external onlyRouter returns (uint256 fee0, uint256 fee1) {
        LPCovenant storage covenant = covenants[covenantId];
        if (!covenant.active) revert UnknownCovenant();
        if (lp != covenant.lp) revert NotCovenantOwner();
        if (liquidityToRemove == 0 || liquidityToRemove > covenant.activeLiquidity) revert ExcessiveRemoval();

        PoolCovenantStats storage stats = poolStats[covenant.poolId];
        bool early = !covenant.flexible && block.number < covenant.unlockBlock;

        if (early) {
            CovenantConfig memory config = _configFor(covenant.poolId);
            uint16 feeBps = CovenantMath.currentExitFeeBps(
                covenant.createdBlock,
                covenant.unlockBlock,
                block.number,
                config.baseExitFeeBps,
                config.maxExitFeeBps
            );
            fee0 = CovenantMath.penalty(amount0Returned, feeBps);
            fee1 = CovenantMath.penalty(amount1Returned, feeBps);
            vault.fund(covenant.poolId, covenant.token0, covenant.token1, covenant.lp, fee0, fee1);

            stats.brokenCovenants += 1;
            stats.totalExitFees0 += fee0;
            stats.totalExitFees1 += fee1;
            emit CovenantBroken(covenantId, covenant.lp, covenant.poolId, liquidityToRemove, fee0, fee1, block.number);
        } else if (!covenant.flexible) {
            stats.completedCovenants += 1;
            emit CovenantCompleted(covenantId, covenant.lp, covenant.poolId, liquidityToRemove, block.number);
        }

        covenant.activeLiquidity -= liquidityToRemove;
        stats.totalLiquidity -= liquidityToRemove;
        if (!covenant.flexible) {
            stats.activeCommittedLiquidity -= liquidityToRemove;
        }

        if (covenant.activeLiquidity == 0) {
            covenant.active = false;
        }

        _updateScore(covenant.poolId);
    }

    function getPoolStats(bytes32 poolId) external view returns (PoolCovenantStats memory) {
        return poolStats[poolId];
    }

    function poolScore(bytes32 poolId) external view returns (uint256) {
        PoolCovenantStats memory stats = poolStats[poolId];
        return PoolScoreMath.score(
            stats.activeCommittedLiquidity,
            stats.totalLiquidity,
            stats.completedCovenants,
            stats.brokenCovenants
        );
    }

    function _configFor(bytes32 poolId) private view returns (CovenantConfig memory) {
        if (hasPoolConfig[poolId]) {
            return poolConfigs[poolId];
        }
        return defaultConfig;
    }

    function _updateScore(bytes32 poolId) private {
        PoolCovenantStats storage stats = poolStats[poolId];
        stats.lastScore = PoolScoreMath.score(
            stats.activeCommittedLiquidity,
            stats.totalLiquidity,
            stats.completedCovenants,
            stats.brokenCovenants
        );

        emit PoolPassportUpdated(
            poolId,
            stats.totalLiquidity,
            stats.activeCommittedLiquidity,
            stats.completedCovenants,
            stats.brokenCovenants,
            stats.totalExitFees0,
            stats.totalExitFees1,
            stats.lastScore
        );
    }
}
