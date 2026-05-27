// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

library CovenantMath {
    uint256 internal constant BPS = 10_000;

    function currentExitFeeBps(
        uint256 createdBlock,
        uint256 unlockBlock,
        uint256 currentBlock,
        uint16 baseExitFeeBps,
        uint16 maxExitFeeBps
    ) internal pure returns (uint16) {
        if (currentBlock >= unlockBlock) {
            return 0;
        }

        if (unlockBlock <= createdBlock) {
            return maxExitFeeBps;
        }

        uint256 totalBlocks = unlockBlock - createdBlock;
        uint256 remainingBlocks = unlockBlock - currentBlock;
        uint256 remainingRatioBps = (remainingBlocks * BPS) / totalBlocks;
        uint256 dynamicFee = uint256(baseExitFeeBps) + ((uint256(maxExitFeeBps) * remainingRatioBps) / BPS);

        if (dynamicFee > maxExitFeeBps) {
            return maxExitFeeBps;
        }

        // Safe because dynamicFee is bounded by maxExitFeeBps, a uint16 value.
        // forge-lint: disable-next-line(unsafe-typecast)
        return uint16(dynamicFee);
    }

    function penalty(uint256 amount, uint16 feeBps) internal pure returns (uint256) {
        if (amount == 0 || feeBps == 0) {
            return 0;
        }

        return (amount * feeBps) / BPS;
    }
}
