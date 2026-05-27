// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface ICovenantVault {
    function fund(
        bytes32 poolId,
        address token0,
        address token1,
        address payer,
        uint256 amount0,
        uint256 amount1
    ) external returns (uint256 paid0, uint256 paid1);

    function balanceOf(bytes32 poolId, address token) external view returns (uint256);
}

