import { readdir, readFile } from "node:fs/promises";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import solc from "solc";

const root = path.resolve("contracts/src");
const projectRoot = path.resolve(".");

async function collect(dir) {
  const entries = await readdir(dir, { withFileTypes: true });
  const files = [];
  for (const entry of entries) {
    const fullPath = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      files.push(...(await collect(fullPath)));
    } else if (entry.name.endsWith(".sol")) {
      files.push(fullPath);
    }
  }
  return files;
}

const files = await collect(root);
const sources = {};

for (const file of files) {
  const sourceName = path.relative(root, file).replaceAll("\\", "/");
  sources[sourceName] = { content: await readFile(file, "utf8") };
}

const input = {
  language: "Solidity",
  sources,
  settings: {
    optimizer: { enabled: true, runs: 200 },
    viaIR: true,
    outputSelection: {
      "*": {
        "*": ["abi", "evm.bytecode.object"],
      },
    },
  },
};

function readCandidate(candidate) {
  const sourceName = path.relative(root, candidate).replaceAll("\\", "/");
  return sources[sourceName]?.content;
}

function findImports(importPath) {
  const normalized = importPath.replaceAll("\\", "/");
  const candidates = [
    path.resolve(root, normalized),
    path.resolve(root, normalized.replace(/^\.\//, "")),
    path.resolve(root, normalized.replace(/^\.\.\//, "")),
    path.resolve(projectRoot, "node_modules", normalized),
  ];

  for (const candidate of candidates) {
    if (existsSync(candidate)) {
      const contents = readCandidate(candidate);
      if (contents) return { contents };
      return { contents: readFileSync(candidate, "utf8") };
    }
  }

  return { error: `Import not found: ${importPath}` };
}

const output = JSON.parse(solc.compile(JSON.stringify(input), { import: findImports }));
const errors = output.errors || [];
const fatal = errors.filter((item) => item.severity === "error");

for (const item of errors) {
  const prefix = item.severity === "error" ? "ERROR" : "WARN";
  console.log(`${prefix}: ${item.formattedMessage.trim()}`);
}

if (fatal.length > 0) {
  process.exitCode = 1;
} else {
  const contractCount = Object.values(output.contracts || {}).reduce(
    (total, contracts) => total + Object.keys(contracts).length,
    0,
  );
  console.log(`Solidity compile passed for ${contractCount} contracts`);
}
