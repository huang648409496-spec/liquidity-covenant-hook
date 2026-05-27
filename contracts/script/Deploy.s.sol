// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {CovenantVault} from "../src/CovenantVault.sol";
import {LiquidityCovenantHook} from "../src/LiquidityCovenantHook.sol";
import {CovenantLiquidityRouter} from "../src/routers/CovenantLiquidityRouter.sol";
import {MockERC20} from "../src/MockERC20.sol";

contract Deploy {
    struct Deployment {
        CovenantVault vault;
        LiquidityCovenantHook hook;
        CovenantLiquidityRouter router;
        MockERC20 token0;
        MockERC20 token1;
    }

    function deploy(address owner) external returns (Deployment memory deployment) {
        CovenantVault vault = new CovenantVault(owner);
        LiquidityCovenantHook hook = new LiquidityCovenantHook(address(vault), owner);
        CovenantLiquidityRouter router = new CovenantLiquidityRouter(address(hook));
        MockERC20 token0 = new MockERC20("Covenant Alpha", "COVA", 18);
        MockERC20 token1 = new MockERC20("Covenant Beta", "COVB", 18);

        deployment = Deployment({
            vault: vault,
            hook: hook,
            router: router,
            token0: token0,
            token1: token1
        });
    }
}

