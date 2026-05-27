import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const files = ["frontend/index.html", "frontend/styles.css", "frontend/app.js"];

for (const file of files) {
  const contents = await readFile(file, "utf8");
  assert(contents.length > 500, `${file} looks too small`);
}

const html = await readFile("frontend/index.html", "utf8");
assert(html.includes("styles.css"), "stylesheet missing");
assert(html.includes("app.js"), "script missing");
assert(html.includes("Pool Passport"), "passport title missing");

const js = await readFile("frontend/app.js", "utf8");
for (const token of ["addCommitted", "breakCovenant", "completeCovenant", "render"]) {
  assert(js.includes(token), `${token} missing`);
}

console.log("Frontend checks passed");

