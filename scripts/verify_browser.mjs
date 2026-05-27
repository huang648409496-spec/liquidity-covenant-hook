import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { existsSync } from "node:fs";
import { mkdir, readFile, writeFile } from "node:fs/promises";
import http from "node:http";
import path from "node:path";

const chromeCandidates = [
  "C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe",
  "C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe",
];

const chromePath = chromeCandidates.find(existsSync);
assert(chromePath, "Chrome or Edge is required for browser verification");

const frontendRoot = path.resolve("frontend");
const screenshotDir = path.resolve("media/screenshots");
const httpPort = 4174;
const debugPort = 9225;

const mime = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
};

const server = http.createServer(async (req, res) => {
  try {
    const url = new URL(req.url || "/", `http://127.0.0.1:${httpPort}`);
    const rel = url.pathname === "/" ? "/index.html" : url.pathname;
    const file = path.normalize(path.join(frontendRoot, rel));
    if (!file.startsWith(frontendRoot)) {
      res.writeHead(403);
      res.end("Forbidden");
      return;
    }
    const body = await readFile(file);
    res.writeHead(200, { "content-type": mime[path.extname(file)] || "application/octet-stream" });
    res.end(body);
  } catch {
    res.writeHead(404);
    res.end("Not found");
  }
});

await new Promise((resolve) => server.listen(httpPort, "127.0.0.1", resolve));

const profileDir = path.resolve(".chrome-verify-profile");
const chrome = spawn(
  chromePath,
  [
    "--headless",
    "--disable-gpu",
    "--no-sandbox",
    `--remote-debugging-port=${debugPort}`,
    `--user-data-dir=${profileDir}`,
    "--window-size=1440,1100",
    `http://127.0.0.1:${httpPort}`,
  ],
  { stdio: "ignore" },
);

async function waitForJson() {
  const deadline = Date.now() + 10_000;
  while (Date.now() < deadline) {
    try {
      const response = await fetch(`http://127.0.0.1:${debugPort}/json/list`);
      const tabs = await response.json();
      const page = tabs.find((tab) => tab.type === "page" && tab.webSocketDebuggerUrl);
      if (page?.webSocketDebuggerUrl) return page.webSocketDebuggerUrl;
    } catch {
      await new Promise((resolve) => setTimeout(resolve, 150));
    }
  }
  throw new Error("Chrome debugging endpoint did not become ready");
}

const ws = new WebSocket(await waitForJson());
let nextId = 1;
const pending = new Map();

ws.addEventListener("message", (event) => {
  const data = JSON.parse(event.data);
  if (data.id && pending.has(data.id)) {
    const { resolve, reject } = pending.get(data.id);
    pending.delete(data.id);
    if (data.error) reject(new Error(data.error.message));
    else resolve(data.result);
  }
});

await new Promise((resolve) => ws.addEventListener("open", resolve, { once: true }));

function send(method, params = {}) {
  const id = nextId++;
  const promise = new Promise((resolve, reject) => pending.set(id, { resolve, reject }));
  ws.send(JSON.stringify({ id, method, params }));
  return promise;
}

async function evaluate(expression) {
  const result = await send("Runtime.evaluate", {
    expression,
    awaitPromise: true,
    returnByValue: true,
  });
  if (result.exceptionDetails) {
    throw new Error(result.exceptionDetails.exception?.description || result.exceptionDetails.text);
  }
  return result.result.value;
}

async function waitForExpression(expression) {
  const deadline = Date.now() + 5_000;
  while (Date.now() < deadline) {
    if (await evaluate(expression)) return;
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  throw new Error(`Timed out waiting for: ${expression}`);
}

try {
  await send("Page.enable");
  await send("Runtime.enable");
  await send("Page.navigate", { url: `http://127.0.0.1:${httpPort}` });
  await waitForExpression("document.readyState === 'complete'");
  await waitForExpression("Boolean(document.querySelector('[data-action=\"addCommitted\"]'))");
  await evaluate("document.querySelector('[data-action=\"addCommitted\"]').click()");
  await evaluate("document.querySelector('[data-action=\"breakCovenant\"]').click()");
  await evaluate("document.querySelector('[data-action=\"addCommitted\"]').click()");
  await evaluate("document.querySelector('[data-action=\"advanceBlocks\"]').click()");
  await evaluate("document.querySelector('[data-action=\"completeCovenant\"]').click()");

  const state = await evaluate(`({
    score: Number(document.querySelector('#scoreValue').textContent),
    vault: Number(document.querySelector('#vaultBalance').textContent),
    rows: document.querySelectorAll('#positionsBody tr').length,
    hasBroken: document.body.textContent.includes('CovenantBroken'),
    hasCompleted: document.body.textContent.includes('CovenantCompleted'),
    noHorizontalOverflow: document.documentElement.scrollWidth <= window.innerWidth + 1
  })`);

  assert(state.score >= 30, "score should remain visible after demo actions");
  assert(state.vault > 0, "early exit should fund the vault");
  assert(state.rows >= 2, "positions table should update");
  assert(state.hasBroken, "CovenantBroken event missing");
  assert(state.hasCompleted, "CovenantCompleted event missing");
  assert(state.noHorizontalOverflow, "desktop layout has horizontal overflow");

  await mkdir(screenshotDir, { recursive: true });
  const screenshot = await send("Page.captureScreenshot", { format: "png", captureBeyondViewport: false });
  await writeFile(path.join(screenshotDir, "browser-verified.png"), Buffer.from(screenshot.data, "base64"));

  console.log("Browser verification passed");
  console.log(JSON.stringify(state, null, 2));
} finally {
  ws.close();
  chrome.kill();
  server.close();
}
