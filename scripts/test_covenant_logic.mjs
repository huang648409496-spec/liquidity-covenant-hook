import assert from "node:assert/strict";

const BPS = 10_000;

function exitFeeBps(createdBlock, unlockBlock, currentBlock, baseExitFeeBps, maxExitFeeBps) {
  if (currentBlock >= unlockBlock) return 0;
  if (unlockBlock <= createdBlock) return maxExitFeeBps;
  const totalBlocks = unlockBlock - createdBlock;
  const remainingBlocks = unlockBlock - currentBlock;
  const remainingRatioBps = Math.floor((remainingBlocks * BPS) / totalBlocks);
  const dynamicFee = baseExitFeeBps + Math.floor((maxExitFeeBps * remainingRatioBps) / BPS);
  return Math.min(dynamicFee, maxExitFeeBps);
}

function penalty(amount, feeBps) {
  return Math.floor((amount * feeBps) / BPS);
}

function score({ totalLiquidity, activeCommittedLiquidity, completedCovenants, brokenCovenants }) {
  let result = 50;
  if (totalLiquidity > 0) {
    const ratioBps = Math.floor((activeCommittedLiquidity * BPS) / totalLiquidity);
    result += Math.min(Math.floor(ratioBps / 250), 40);
  }
  result += Math.min(completedCovenants * 3, 15);
  result -= Math.min(brokenCovenants * 10, 40);
  return Math.max(0, Math.min(100, result));
}

class CovenantPool {
  constructor() {
    this.block = 1000;
    this.nextId = 1;
    this.positions = new Map();
    this.stats = {
      totalLiquidity: 0,
      activeCommittedLiquidity: 0,
      completedCovenants: 0,
      brokenCovenants: 0,
      totalExitFees0: 0,
      totalExitFees1: 0,
    };
  }

  add({ lp, liquidity, amount0, amount1, commitmentBlocks = 0 }) {
    const id = `COV-${this.nextId++}`;
    const flexible = commitmentBlocks === 0;
    this.positions.set(id, {
      id,
      lp,
      liquidity,
      activeLiquidity: liquidity,
      amount0,
      amount1,
      createdBlock: this.block,
      unlockBlock: flexible ? this.block : this.block + commitmentBlocks,
      flexible,
      active: true,
    });
    this.stats.totalLiquidity += liquidity;
    if (!flexible) this.stats.activeCommittedLiquidity += liquidity;
    return id;
  }

  close(id, { liquidityToRemove, amount0Returned, amount1Returned }) {
    const position = this.positions.get(id);
    assert(position?.active, "unknown or inactive covenant");
    assert(liquidityToRemove > 0, "zero removal");
    assert(liquidityToRemove <= position.activeLiquidity, "excessive removal");

    const early = !position.flexible && this.block < position.unlockBlock;
    let fee0 = 0;
    let fee1 = 0;

    if (early) {
      const fee = exitFeeBps(position.createdBlock, position.unlockBlock, this.block, 100, 500);
      fee0 = penalty(amount0Returned, fee);
      fee1 = penalty(amount1Returned, fee);
      this.stats.brokenCovenants += 1;
      this.stats.totalExitFees0 += fee0;
      this.stats.totalExitFees1 += fee1;
    } else if (!position.flexible) {
      this.stats.completedCovenants += 1;
    }

    position.activeLiquidity -= liquidityToRemove;
    this.stats.totalLiquidity -= liquidityToRemove;
    if (!position.flexible) this.stats.activeCommittedLiquidity -= liquidityToRemove;
    if (position.activeLiquidity === 0) position.active = false;

    return { early, fee0, fee1 };
  }

  mine(blocks) {
    this.block += blocks;
  }

  score() {
    return score(this.stats);
  }
}

assert.equal(exitFeeBps(0, 100, 0, 100, 500), 500);
assert.equal(exitFeeBps(0, 100, 100, 100, 500), 0);
assert.equal(penalty(10_000, 500), 500);
assert.equal(score({ totalLiquidity: 0, activeCommittedLiquidity: 0, completedCovenants: 0, brokenCovenants: 0 }), 50);

const pool = new CovenantPool();
assert.equal(pool.score(), 50);

const flexibleId = pool.add({ lp: "LP-A", liquidity: 1_000, amount0: 100_000, amount1: 100_000 });
assert.equal(pool.score(), 50);
assert.ok(flexibleId.startsWith("COV-"));

const committedId = pool.add({
  lp: "LP-B",
  liquidity: 1_000,
  amount0: 100_000,
  amount1: 100_000,
  commitmentBlocks: 50,
});
assert.equal(pool.score(), 70);

const early = pool.close(committedId, {
  liquidityToRemove: 1_000,
  amount0Returned: 100_000,
  amount1Returned: 100_000,
});
assert.equal(early.early, true);
assert.equal(early.fee0, 5_000);
assert.equal(early.fee1, 5_000);
assert.equal(pool.stats.brokenCovenants, 1);
assert.equal(pool.score(), 40);

const matureId = pool.add({
  lp: "LP-C",
  liquidity: 1_200,
  amount0: 120_000,
  amount1: 120_000,
  commitmentBlocks: 50,
});
pool.mine(50);
const mature = pool.close(matureId, {
  liquidityToRemove: 1_200,
  amount0Returned: 120_000,
  amount1Returned: 120_000,
});
assert.equal(mature.early, false);
assert.equal(mature.fee0, 0);
assert.equal(mature.fee1, 0);
assert.equal(pool.stats.completedCovenants, 1);

console.log("Covenant logic tests passed");
console.log(JSON.stringify({ block: pool.block, score: pool.score(), stats: pool.stats }, null, 2));

