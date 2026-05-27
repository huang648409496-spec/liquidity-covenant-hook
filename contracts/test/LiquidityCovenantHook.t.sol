// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {CovenantVault} from "../src/CovenantVault.sol";
import {LiquidityCovenantHook} from "../src/LiquidityCovenantHook.sol";
import {CovenantLiquidityRouter} from "../src/routers/CovenantLiquidityRouter.sol";
import {MockERC20} from "../src/MockERC20.sol";

contract LiquidityCovenantHookTest {
    function testOpenFlexibleLiquidity() public {
        CovenantVault vault = new CovenantVault(address(this));
        LiquidityCovenantHook hook = new LiquidityCovenantHook(address(vault), address(this));
        CovenantLiquidityRouter router = new CovenantLiquidityRouter(address(hook));
        hook.setRouter(address(router));
        vault.setHook(address(hook));

        MockERC20 token0 = new MockERC20("Covenant A", "COVA", 18);
        MockERC20 token1 = new MockERC20("Covenant B", "COVB", 18);
        bytes32 poolId = keccak256("POOL");

        bytes32 covenantId = router.addFlexibleLiquidity(
            poolId,
            address(token0),
            address(token1),
            1_000,
            100 ether,
            100 ether,
            keccak256("FLEX")
        );

        assert(covenantId != bytes32(0));
        assert(hook.poolScore(poolId) == 50);
    }

    function testOpenCommittedLiquidityRaisesScore() public {
        CovenantVault vault = new CovenantVault(address(this));
        LiquidityCovenantHook hook = new LiquidityCovenantHook(address(vault), address(this));
        CovenantLiquidityRouter router = new CovenantLiquidityRouter(address(hook));
        hook.setRouter(address(router));
        vault.setHook(address(hook));

        MockERC20 token0 = new MockERC20("Covenant A", "COVA", 18);
        MockERC20 token1 = new MockERC20("Covenant B", "COVB", 18);
        bytes32 poolId = keccak256("POOL");

        router.addCommittedLiquidity(
            poolId,
            address(token0),
            address(token1),
            1_000,
            100 ether,
            100 ether,
            50,
            keccak256("LOCK")
        );

        assert(hook.poolScore(poolId) == 90);
    }
}

