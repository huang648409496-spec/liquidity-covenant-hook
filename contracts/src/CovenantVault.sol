// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IERC20Minimal {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

contract CovenantVault {
    address public owner;
    address public hook;
    address public treasury;

    mapping(bytes32 poolId => mapping(address token => uint256 balance)) private balances;

    event OwnerUpdated(address indexed oldOwner, address indexed newOwner);
    event HookUpdated(address indexed oldHook, address indexed newHook);
    event TreasuryUpdated(address indexed oldTreasury, address indexed newTreasury);
    event CovenantVaultFunded(
        bytes32 indexed poolId,
        address indexed payer,
        address indexed token0,
        address token1,
        uint256 amount0,
        uint256 amount1
    );

    error NotOwner();
    error NotHook();
    error ZeroAddress();
    error TransferFailed();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier onlyHook() {
        if (msg.sender != hook) revert NotHook();
        _;
    }

    constructor(address initialOwner) {
        owner = initialOwner == address(0) ? msg.sender : initialOwner;
        treasury = owner;
    }

    function setOwner(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert ZeroAddress();
        emit OwnerUpdated(owner, newOwner);
        owner = newOwner;
    }

    function setHook(address newHook) external onlyOwner {
        if (newHook == address(0)) revert ZeroAddress();
        emit HookUpdated(hook, newHook);
        hook = newHook;
    }

    function setTreasury(address newTreasury) external onlyOwner {
        if (newTreasury == address(0)) revert ZeroAddress();
        emit TreasuryUpdated(treasury, newTreasury);
        treasury = newTreasury;
    }

    function fund(
        bytes32 poolId,
        address token0,
        address token1,
        address payer,
        uint256 amount0,
        uint256 amount1
    ) external onlyHook returns (uint256 paid0, uint256 paid1) {
        if (amount0 > 0) {
            _pull(token0, payer, amount0);
            balances[poolId][token0] += amount0;
            paid0 = amount0;
        }

        if (amount1 > 0) {
            _pull(token1, payer, amount1);
            balances[poolId][token1] += amount1;
            paid1 = amount1;
        }

        emit CovenantVaultFunded(poolId, payer, token0, token1, paid0, paid1);
    }

    function balanceOf(bytes32 poolId, address token) external view returns (uint256) {
        return balances[poolId][token];
    }

    function _pull(address token, address payer, uint256 amount) private {
        if (token == address(0) || payer == address(0)) revert ZeroAddress();
        bool ok = IERC20Minimal(token).transferFrom(payer, address(this), amount);
        if (!ok) revert TransferFailed();
    }
}

