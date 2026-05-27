// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

library PoolScoreMath {
    function score(
        uint256 activeCommittedLiquidity,
        uint256 totalLiquidity,
        uint256 completedCovenants,
        uint256 brokenCovenants
    ) internal pure returns (uint256) {
        int256 result = 50;

        if (totalLiquidity > 0) {
            uint256 ratioBps = (activeCommittedLiquidity * 10_000) / totalLiquidity;
            uint256 ratioBonus = ratioBps / 250;
            if (ratioBonus > 40) {
                ratioBonus = 40;
            }
            // Safe because ratioBonus is capped at 40.
            // forge-lint: disable-next-line(unsafe-typecast)
            result += int256(ratioBonus);
        }

        uint256 completionBonus = completedCovenants * 3;
        if (completionBonus > 15) {
            completionBonus = 15;
        }
        // Safe because completionBonus is capped at 15.
        // forge-lint: disable-next-line(unsafe-typecast)
        result += int256(completionBonus);

        uint256 breachPenalty = brokenCovenants * 10;
        if (breachPenalty > 40) {
            breachPenalty = 40;
        }
        // Safe because breachPenalty is capped at 40.
        // forge-lint: disable-next-line(unsafe-typecast)
        result -= int256(breachPenalty);

        if (result < 0) {
            return 0;
        }
        if (result > 100) {
            return 100;
        }

        // Safe because result is clamped to [0, 100].
        // forge-lint: disable-next-line(unsafe-typecast)
        return uint256(result);
    }
}
