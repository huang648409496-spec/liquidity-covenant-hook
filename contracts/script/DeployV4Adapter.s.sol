// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {HookMiner} from "@uniswap/v4-periphery/src/utils/HookMiner.sol";

import {ILiquidityCovenantHook} from "../src/interfaces/ILiquidityCovenantHook.sol";
import {LiquidityCovenantV4Hook} from "../src/v4/LiquidityCovenantV4Hook.sol";

contract DeployV4AdapterScript is Script {
    address internal constant CREATE2_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;
    uint160 internal constant HOOK_FLAGS = uint160(Hooks.AFTER_ADD_LIQUIDITY_FLAG | Hooks.AFTER_REMOVE_LIQUIDITY_FLAG);

    function run() external returns (LiquidityCovenantV4Hook adapter) {
        IPoolManager poolManager = IPoolManager(vm.envAddress("POOL_MANAGER"));
        ILiquidityCovenantHook covenantCore = ILiquidityCovenantHook(vm.envAddress("COVENANT_CORE"));
        bytes memory constructorArgs = abi.encode(poolManager, covenantCore);

        (address expectedAdapter, bytes32 salt) =
            HookMiner.find(CREATE2_DEPLOYER, HOOK_FLAGS, type(LiquidityCovenantV4Hook).creationCode, constructorArgs);

        console2.log("Expected V4 adapter:", expectedAdapter);
        console2.log("Expected hook flags:", uint256(uint160(expectedAdapter) & Hooks.ALL_HOOK_MASK));
        console2.log("Salt:");
        console2.logBytes32(salt);

        vm.broadcast();
        adapter = new LiquidityCovenantV4Hook{salt: salt}(poolManager, covenantCore);
        require(address(adapter) == expectedAdapter, "V4 adapter address mismatch");
    }
}
