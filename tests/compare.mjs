import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { relative } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { vectors } from "./vectors.mjs";

const [, , bin, work] = process.argv;
const inputs = [...vectors()];
const rows = inputs.map(row => JSON.stringify([row]));
assert.equal(new Set(rows).size, rows.length, "duplicate test vector");
assert.ok(rows.length >= 1200);
const actual = execFileSync(bin, [], {
  input: rows.join("\n") + "\n",
  encoding: "utf8",
  maxBuffer: 8 * 1024 * 1024,
}).trimEnd().split("\n").map(s => JSON.parse(s));
assert.equal(actual.length, inputs.length);

const root = new URL("file:///tmp/astro-comparison/");
let failures = 0;
for (const version of ["7.3.5", "7.4.14", "7.5.2"]) {
  const lib = await import(pathToFileURL(work + "/" + version + "/dist/core/build/common.js"));
  let files = 0, urls = 0, different = 0;
  for (const [i, route] of inputs.entries()) {
    // Astro 7.3.5 did not yet special-case /3xx. Its URL builder is private.
    const { pathname, format, base, trailingSlash, type, isIndex } = route;
    const encoded = encodeURI(pathname);
    const folder = version === "7.3.5"
      ? lib.getOutFolder({ buildOutput: "static", config: { outDir: root, build: { format } } }, encoded, route)
      : lib.getOutFolder({ outRoot: root, buildFormat: format, pathname: encoded, routeData: route });
    const target = lib.getOutFile(format, folder, encoded, route);
    const file = relative(fileURLToPath(root), fileURLToPath(target));
    const url = version === "7.3.5" ? undefined :
      lib.getUrlForPath(pathname, base, "https://example.org", format, trailingSlash, type, isIndex).pathname;
    const plan = actual[i].plans?.[0];
    if (version === "7.3.5" && pathname === "/3xx" && format === "directory" && type !== "endpoint") {
      assert.equal(file, "3xx/index.html");
      assert.equal(plan.file, "3xx.html");
      different++;
      continue;
    }
    if (!plan || plan.file !== file || (url !== undefined && plan.url !== url) || actual[i].conflict !== null) {
      if (++failures <= 10) console.error(JSON.stringify({ version, route, file, url, actual: actual[i] }));
    }
    files++;
    if (url !== undefined) urls++;
  }
  console.log(version, { files, urls, different });
}
assert.equal(failures, 0);
console.log("PASS Astro static output comparisons");
