const BPS = 10_000;
const nf = new Intl.NumberFormat("en-US");
const tokenFmt = new Intl.NumberFormat("en-US", {
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
});

const els = {
  scoreRing: document.querySelector("#scoreRing"),
  scoreValue: document.querySelector("#scoreValue"),
  scoreLabel: document.querySelector("#scoreLabel"),
  blockNumber: document.querySelector("#blockNumber"),
  committedLiquidity: document.querySelector("#committedLiquidity"),
  totalLiquidity: document.querySelector("#totalLiquidity"),
  completedCovenants: document.querySelector("#completedCovenants"),
  brokenCovenants: document.querySelector("#brokenCovenants"),
  vaultBalance: document.querySelector("#vaultBalance"),
  vault0: document.querySelector("#vault0"),
  vault1: document.querySelector("#vault1"),
  positionsBody: document.querySelector("#positionsBody"),
  eventList: document.querySelector("#eventList"),
  addressGrid: document.querySelector("#addressGrid"),
  txGrid: document.querySelector("#txGrid"),
  commitmentBlocks: document.querySelector("#commitmentBlocks"),
  liquidityInput: document.querySelector("#liquidityInput"),
  poolIdValue: document.querySelector("#poolIdValue"),
};

const initialState = () => ({
  block: 1000,
  nextId: 1,
  vault0: 0,
  vault1: 0,
  positions: [],
  events: [],
  stats: {
    totalLiquidity: 0,
    activeCommittedLiquidity: 0,
    completedCovenants: 0,
    brokenCovenants: 0,
  },
});

let state = initialState();

function currentScore() {
  let result = 50;
  if (state.stats.totalLiquidity > 0) {
    const ratioBps = Math.floor((state.stats.activeCommittedLiquidity * BPS) / state.stats.totalLiquidity);
    result += Math.min(Math.floor(ratioBps / 250), 40);
  }
  result += Math.min(state.stats.completedCovenants * 3, 15);
  result -= Math.min(state.stats.brokenCovenants * 10, 40);
  return Math.max(0, Math.min(100, result));
}

function scoreLabel(score) {
  if (score >= 80) return "Strong Covenant";
  if (score >= 60) return "Healthy";
  if (score >= 40) return "Watch";
  return "High Exit Risk";
}

function exitFeeBps(position) {
  if (state.block >= position.unlockBlock || position.flexible) return 0;
  const totalBlocks = position.unlockBlock - position.createdBlock;
  const remainingBlocks = position.unlockBlock - state.block;
  const remainingRatioBps = Math.floor((remainingBlocks * BPS) / totalBlocks);
  return Math.min(100 + Math.floor((500 * remainingRatioBps) / BPS), 500);
}

function penalty(amount, feeBps) {
  return Math.floor((amount * feeBps) / BPS);
}

function emit(name, detail, severity = "green") {
  state.events.unshift({
    id: `EVT-${String(state.events.length + 1).padStart(3, "0")}`,
    name,
    detail,
    severity,
    block: state.block,
  });
  state.events = state.events.slice(0, 12);
}

function addFlexible() {
  const liquidity = Number(els.liquidityInput.value || 900);
  const position = {
    id: `COV-${state.nextId++}`,
    lp: "LP-FLEX",
    flexible: true,
    liquidity,
    activeLiquidity: liquidity,
    createdBlock: state.block,
    unlockBlock: state.block,
    active: true,
    amount0: liquidity * 100,
    amount1: liquidity * 100,
    status: "Active",
  };
  state.positions.push(position);
  state.stats.totalLiquidity += liquidity;
  emit("FlexibleLiquidityAdded", `${position.id} added ${nf.format(liquidity)} liquidity`, "amber");
  emit("PoolPassportUpdated", `Score is ${currentScore()}`, "green");
  render();
}

function addCommitted() {
  const liquidity = Number(els.liquidityInput.value || 1200);
  const commitmentBlocks = Math.max(20, Number(els.commitmentBlocks.value || 50));
  const position = {
    id: `COV-${state.nextId++}`,
    lp: `LP-${String.fromCharCode(64 + Math.min(state.nextId, 26))}`,
    flexible: false,
    liquidity,
    activeLiquidity: liquidity,
    createdBlock: state.block,
    unlockBlock: state.block + commitmentBlocks,
    active: true,
    amount0: liquidity * 100,
    amount1: liquidity * 100,
    status: "Active",
  };
  state.positions.push(position);
  state.stats.totalLiquidity += liquidity;
  state.stats.activeCommittedLiquidity += liquidity;
  emit("CovenantCreated", `${position.id} unlocks at block ${position.unlockBlock}`, "green");
  emit("PoolPassportUpdated", `Score is ${currentScore()}`, "green");
  render();
}

function firstActiveCommitted(predicate = () => true) {
  return state.positions.find((position) => position.active && !position.flexible && predicate(position));
}

function breakCovenant() {
  let position = firstActiveCommitted((item) => state.block < item.unlockBlock);
  if (!position) {
    addCommitted();
    position = firstActiveCommitted((item) => state.block < item.unlockBlock);
  }

  const feeBps = exitFeeBps(position);
  const fee0 = penalty(position.amount0, feeBps);
  const fee1 = penalty(position.amount1, feeBps);
  state.vault0 += fee0;
  state.vault1 += fee1;
  state.stats.brokenCovenants += 1;
  state.stats.totalLiquidity -= position.activeLiquidity;
  state.stats.activeCommittedLiquidity -= position.activeLiquidity;
  position.activeLiquidity = 0;
  position.active = false;
  position.status = "Broken";

  emit("CovenantBroken", `${position.id} paid ${tokenFmt.format((fee0 + fee1) / 100)} COV`, "red");
  emit("CovenantVaultFunded", `Vault balance is ${tokenFmt.format((state.vault0 + state.vault1) / 100)} COV`, "green");
  emit("PoolPassportUpdated", `Score is ${currentScore()}`, "amber");
  render();
}

function advanceBlocks() {
  const activeCommitted = firstActiveCommitted();
  const target = activeCommitted ? activeCommitted.unlockBlock : state.block + 50;
  state.block = Math.max(state.block + 1, target);
  emit("BlocksAdvanced", `Current block is ${state.block}`, "amber");
  render();
}

function completeCovenant() {
  let position = firstActiveCommitted((item) => state.block >= item.unlockBlock);
  if (!position) {
    addCommitted();
    advanceBlocks();
    position = firstActiveCommitted((item) => state.block >= item.unlockBlock);
  }

  state.stats.completedCovenants += 1;
  state.stats.totalLiquidity -= position.activeLiquidity;
  state.stats.activeCommittedLiquidity -= position.activeLiquidity;
  position.activeLiquidity = 0;
  position.active = false;
  position.status = "Completed";

  emit("CovenantCompleted", `${position.id} exited after maturity`, "green");
  emit("PoolPassportUpdated", `Score is ${currentScore()}`, "green");
  render();
}

function resetDemo() {
  state = initialState();
  emit("DemoReset", "Pool Passport cleared", "amber");
  render();
}

function tagFor(position) {
  if (position.status === "Broken") return `<span class="tag red">Broken</span>`;
  if (position.status === "Completed") return `<span class="tag green">Completed</span>`;
  return `<span class="tag">Active</span>`;
}

function modeFor(position) {
  return position.flexible ? `<span class="tag">Flexible</span>` : `<span class="tag green">Committed</span>`;
}

function renderPositions() {
  if (state.positions.length === 0) {
    els.positionsBody.innerHTML = `
      <tr>
        <td colspan="6">No LP positions yet</td>
      </tr>
    `;
    return;
  }

  els.positionsBody.innerHTML = state.positions
    .map(
      (position) => `
        <tr>
          <td>${position.id}</td>
          <td>${position.lp}</td>
          <td>${modeFor(position)}</td>
          <td>${nf.format(position.activeLiquidity)}</td>
          <td>${position.flexible ? "Open" : nf.format(position.unlockBlock)}</td>
          <td>${tagFor(position)}</td>
        </tr>
      `,
    )
    .join("");
}

function renderEvents() {
  if (state.events.length === 0) {
    els.eventList.innerHTML = `
      <div class="event">
        <div class="event-top">
          <span class="event-name">PoolPassportReady</span>
          <span class="tag green">Live</span>
        </div>
        <small>Block ${state.block}</small>
      </div>
    `;
    return;
  }

  els.eventList.innerHTML = state.events
    .map(
      (event) => `
        <div class="event">
          <div class="event-top">
            <span class="event-name">${event.name}</span>
            <span class="tag ${event.severity === "red" ? "red" : event.severity === "green" ? "green" : ""}">${event.id}</span>
          </div>
          <small>Block ${event.block} / ${event.detail}</small>
        </div>
      `,
    )
    .join("");
}

function shortAddress(address) {
  if (!address || address.length < 12) return address || "TBD";
  return `${address.slice(0, 6)}...${address.slice(-4)}`;
}

async function renderDeployment() {
  try {
    const response = await fetch("deployment.json", { cache: "no-store" });
    const deployment = await response.json();
    els.poolIdValue.textContent = shortAddress(deployment.v4Pool?.poolId);

    const rows = [
      ["Vault", deployment.contracts.CovenantVault, "address"],
      ["Hook Core", deployment.contracts.LiquidityCovenantHook, "address"],
      ["V4 Adapter", deployment.contracts.LiquidityCovenantV4Hook, "address"],
      ["V4 Pool ID", deployment.v4Pool?.poolId, "hash"],
      ["PoolManager", deployment.contracts.PoolManager, "address"],
      ["Token0", deployment.contracts.Token0, "address"],
      ["Token1", deployment.contracts.Token1, "address"],
      ["Deployer", deployment.deployer, "address"],
    ];

    els.addressGrid.innerHTML = rows
      .filter(([, value]) => Boolean(value))
      .map(([label, value, kind]) => {
        const href = `${deployment.explorerBase}/address/${value}`;
        const valueEl =
          kind === "address"
            ? `<a href="${href}" target="_blank" rel="noreferrer">${shortAddress(value)}</a>`
            : `<span>${shortAddress(value)}</span>`;
        return `
          <div class="address-item">
            <span>${label}</span>
            ${valueEl}
          </div>
        `;
      })
      .join("");

    const txRows = [
      ["Add Broken", deployment.demoTransactions?.addBrokenCovenant],
      ["Break", deployment.demoTransactions?.breakBrokenCovenant],
      ["Add Mature", deployment.demoTransactions?.addMatureCovenant],
      ["Complete", deployment.demoTransactions?.completeCovenant],
      ["V4 Adapter", deployment.v4Adapter?.deployTx],
      ["Authorize V4", deployment.v4Adapter?.authorizeTx],
      ["Init V4 Pool", deployment.v4Pool?.initializeTx],
    ].filter(([, hash]) => Boolean(hash));

    els.txGrid.innerHTML = txRows
      .map(([label, hash]) => {
        const href = `${deployment.explorerBase}/tx/${hash}`;
        return `
          <div class="address-item">
            <span>${label} TX</span>
            <a href="${href}" target="_blank" rel="noreferrer">${shortAddress(hash)}</a>
          </div>
        `;
      })
      .join("");
  } catch {
    els.addressGrid.innerHTML = `
      <div class="address-item">
        <span>Status</span>
        <a href="#">deployment.json unavailable</a>
      </div>
    `;
    els.txGrid.innerHTML = "";
  }
}

function render() {
  const score = currentScore();
  els.scoreRing.style.setProperty("--score", score);
  els.scoreValue.textContent = score;
  els.scoreLabel.textContent = scoreLabel(score);
  els.blockNumber.textContent = nf.format(state.block);
  els.committedLiquidity.textContent = nf.format(state.stats.activeCommittedLiquidity);
  els.totalLiquidity.textContent = nf.format(state.stats.totalLiquidity);
  els.completedCovenants.textContent = nf.format(state.stats.completedCovenants);
  els.brokenCovenants.textContent = nf.format(state.stats.brokenCovenants);
  els.vault0.textContent = tokenFmt.format(state.vault0 / 100);
  els.vault1.textContent = tokenFmt.format(state.vault1 / 100);
  els.vaultBalance.textContent = tokenFmt.format((state.vault0 + state.vault1) / 100);
  renderPositions();
  renderEvents();
}

const actions = {
  addFlexible,
  addCommitted,
  breakCovenant,
  advanceBlocks,
  completeCovenant,
  resetDemo,
};

document.addEventListener("click", (event) => {
  const button = event.target.closest("[data-action]");
  if (!button) return;
  actions[button.dataset.action]?.();
});

emit("PoolPassportReady", "Covenant pool initialized", "green");
render();
renderDeployment();
