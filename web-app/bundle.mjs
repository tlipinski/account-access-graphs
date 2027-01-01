// Packs the page, both WebAssembly modules and the examples into one HTML
// file that also works when opened from disk. Run by build.sh.
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { build } from "esbuild";

process.chdir(import.meta.dirname);

async function bundle(entry, loader) {
  const { outputFiles } = await build({
    entryPoints: [entry], bundle: true, minify: true, write: false,
    format: "iife", target: "es2022", loader, legalComments: "none",
  });
  return outputFiles[0].text;
}

writeFileSync("build/worker.bundle.txt", await bundle("src/worker.js", { ".wasm": "binary" }));
const script = await bundle("src/app.js", { ".txt": "text" });
if (/<\/script|<!--/i.test(script)) throw new Error("the script would end its own <script> element");

// The browser itself then enforces that the page sends nothing: there is no
// connect-src, img-src or form-action that would let data out.
const hash = createHash("sha256").update(script).digest("base64");
const csp = [
  "default-src 'none'", `script-src 'sha256-${hash}' 'wasm-unsafe-eval' blob:`, "worker-src blob:",
  "style-src 'unsafe-inline'", "form-action 'none'", "base-uri 'none'",
].join("; ");

// The licences travel inside the page, so that a downloaded copy has them too.
const escape = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/"/g, "&quot;");
const licences = JSON.parse(readFileSync("licences/index.json", "utf8")).map(({ name, licence, source, files }) => {
  const text = files.map((f) => readFileSync(f, "utf8").trim()).join("\n\n" + "-".repeat(72) + "\n\n");
  const from = source ? `<p>Source: <a href="${escape(source)}" target="_blank" rel="noopener noreferrer">${escape(source)}</a></p>` : "";
  return `  <details class="border-t border-line py-1.5"><summary class="cursor-pointer">${escape(name)} <span class="text-muted">(${escape(licence)})</span></summary>${from}<pre class="my-1.5 max-h-[50vh] overflow-auto bg-page p-2 font-mono text-[12px] leading-[1.4] whitespace-pre-wrap">${escape(text)}</pre></details>`;
}).join("\n");

execFileSync(process.execPath, ["node_modules/@tailwindcss/cli/dist/index.mjs", "-i", "src/style.css", "-o", "build/style.css", "--minify"],
  { stdio: ["ignore", "ignore", "inherit"] });

const parts = { CSP: csp, LICENCES: licences, STYLE: readFileSync("build/style.css", "utf8"), SCRIPT: script };
const html = readFileSync("src/index.html", "utf8").replace(/%(CSP|STYLE|LICENCES|SCRIPT)%/g, (_, key) => parts[key]);
mkdirSync("dist", { recursive: true });
writeFileSync("dist/aag.html", html);
console.log(`web-app/dist/aag.html: ${(html.length / 1e6).toFixed(1)} MB`);
