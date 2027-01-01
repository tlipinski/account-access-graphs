// Usage: node docs/walkthrough.mjs
//
// Makes the pictures of the walkthrough in ../README.md: goes through its
// steps in web-app/dist/aag.html (run web-app/build.sh first) with real
// clicks, and marks on the pictures where to click. Also makes my-accounts.svg. Needs node 22 or later
// and Chromium or Chrome ($CHROMIUM: its command).
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const page = pathToFileURL(join(import.meta.dirname, "../web-app/dist/aag.html")).href;
const out = join(import.meta.dirname, "walkthrough");
mkdirSync(out, { recursive: true });

// ------------------------------------------------------------ the browser

const profile = mkdtempSync(join(tmpdir(), "walkthrough-"));
const browser = spawn(process.env.CHROMIUM ?? "chromium", ["--headless", "--disable-gpu", "--hide-scrollbars",
  "--remote-debugging-port=0", `--user-data-dir=${profile}`, "about:blank"], { stdio: ["ignore", "ignore", "pipe"] });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const port = await new Promise((resolve, reject) => {
  let text = "";
  browser.stderr.on("data", (d) => {
    text += d;
    const m = /ws:\/\/[^:]+:(\d+)\//.exec(text);
    if (m) resolve(m[1]);
  });
  browser.on("error", reject);
  browser.on("exit", () => reject(new Error(`the browser ended:\n${text}`)));
});
const tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === "page");
const socket = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise((r) => { socket.onopen = r; });
const waiting = new Map();
let lastId = 0;
socket.onmessage = ({ data }) => {
  const { id, result, error } = JSON.parse(data);
  if (!waiting.has(id)) return;
  const [resolve, reject] = waiting.get(id);
  waiting.delete(id);
  error ? reject(new Error(error.message)) : resolve(result);
};
const send = (method, params = {}) => new Promise((resolve, reject) => {
  waiting.set(++lastId, [resolve, reject]);
  socket.send(JSON.stringify({ id: lastId, method, params }));
});

/** Runs a function in the page. */
async function run(f, ...args) {
  const { result, exceptionDetails } = await send("Runtime.evaluate",
    { expression: `(${f})(...${JSON.stringify(args)})`, awaitPromise: true, returnByValue: true });
  if (exceptionDetails) throw new Error(exceptionDetails.exception?.description ?? exceptionDetails.text);
  return result.value;
}

async function until(f, ...args) {
  for (let i = 0; i < 100; i++) {
    if (await run(f, ...args)) return;
    await sleep(100);
  }
  throw new Error(`waited too long for ${f}`);
}

const size = (width, height) => send("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: 2, mobile: false });
const analysed = async () => {
  await sleep(300); // the page waits a moment before it analyses
  await until(() => document.getElementById("status").textContent === "");
  await sleep(100);
};

// An element is given as a selector, or as [selector, text]: the first with
// that text in it.

/** Its box, as [left, top, width, height]. */
async function box(what) {
  const b = await run((s, t) => {
    const e = [...document.querySelectorAll(s)].find((x) => x.textContent.includes(t));
    const r = e?.getBoundingClientRect();
    return r && [r.left, r.top, r.width, r.height];
  }, ...[what].flat(), ...(Array.isArray(what) ? [] : [""]));
  assert.ok(b, `not on the page: ${what}`);
  return b;
}
const mouse = (type, x, y) => send("Input.dispatchMouseEvent", { type, x, y, button: type === "mouseMoved" ? "none" : "left", clickCount: 1 });
async function point(what) {
  const [x, y, w, h] = await box(what);
  await mouse("mouseMoved", x + w / 2, y + h / 2);
  return [x + w / 2, y + h / 2];
}
async function click(what) {
  const at = await point(what);
  await mouse("mousePressed", ...at);
  await mouse("mouseReleased", ...at);
}
const awayWithMouse = () => mouse("mouseMoved", 1, 1);

/** A picture of what is around the elements in `around` (all: the window),
 * with a ring around each element in `marks`, numbered if there are more. */
async function shot(name, { around, marks = [], margin = 0 } = {}) {
  for (const [i, m] of marks.entries()) {
    await run((n, numbered, [x, y, w, h]) => {
      const pad = 4, colour = "#d6246e";
      const ring = document.createElement("div");
      ring.className = "walkthrough-mark";
      ring.style.cssText = `position:fixed;z-index:99;pointer-events:none;left:${x - pad}px;top:${y - pad}px;width:${w + 2 * pad}px;height:${h + 2 * pad}px;border:3px solid ${colour};border-radius:9px`;
      const badge = document.createElement("div");
      badge.textContent = n;
      badge.style.cssText = `position:absolute;right:-17px;top:-6px;width:24px;height:24px;border-radius:50%;background:${colour};color:#fff;font:700 14px/24px sans-serif;text-align:center;box-shadow:0 0 0 2px #fff`;
      if (numbered) ring.append(badge);
      (document.querySelector("dialog[open]") ?? document.body).append(ring);
    }, i + 1, marks.length > 1, await box(m));
  }
  let clip;
  if (around) {
    const boxes = await Promise.all(around.map(box));
    const left = Math.min(...boxes.map((b) => b[0])) - margin, top = Math.min(...boxes.map((b) => b[1])) - margin;
    const right = Math.max(...boxes.map((b) => b[0] + b[2])) + margin, bottom = Math.max(...boxes.map((b) => b[1] + b[3])) + margin;
    const [scrollX, scrollY] = await run(() => [window.scrollX, window.scrollY]);
    const width = await run(() => document.documentElement.clientWidth);
    const x = Math.max(0, left), y = Math.max(0, top + scrollY);
    clip = { x: x + scrollX, y, width: Math.min(width, right) - x, height: bottom + scrollY - y, scale: 1 };
  }
  const { data } = await send("Page.captureScreenshot", { format: "webp", quality: 88, ...(clip ? { clip } : {}) });
  writeFileSync(join(out, `${name}.webp`), Buffer.from(data, "base64"));
  await run(() => document.querySelectorAll(".walkthrough-mark").forEach((e) => e.remove()));
}

// ------------------------------------------------------------ the steps

const FORM = [500, 1000], WINDOW = [1100, 700], DEVICE = [1100, 1150], LARGE = [1400, 1300];
const template = ["#blocks button", "From a template"];

async function add(number, id, account) {
  await size(...FORM);
  await click(template);
  await run((v) => {
    const what = document.getElementById("add-what");
    what.value = v;
    what.dispatchEvent(new Event("change"));
    document.activeElement.blur();
  }, id);
  await shot(`${number}-${id}-form`, { around: ["#add-dialog"], marks: ["#add-what", "#add-ok"] });
  await click("#add-ok");
  await until(() => !document.querySelector("dialog[open]"));
  await size(...(account ? LARGE : DEVICE));
  await awayWithMouse();
  await analysed();
  if (!account) return shot(`${number}-${id}`, { around: ["main > .edit", "main > .view"], margin: 6 });
  const card = `[data-account="${account}"]`;
  await run((c) => document.querySelector(c).scrollIntoView({ block: "center" }), card);
  await shot(`${number}-${id}-card`, { around: [card], margin: 6 });
  await run(() => scrollTo(0, 0));
  if (number < 5) await shot(`${number}-${id}-drawing`, { around: ["#drawing svg"] }); // the last one is my-accounts.svg
}

const attackers = () => run(() => Object.fromEntries([...document.querySelectorAll("#attackers tr")]
  .map((r) => [r.cells[0].firstChild.textContent, r.cells[1].textContent])));

try {
  await size(...WINDOW);
  await send("Emulation.setEmulatedMedia", { features: [{ name: "prefers-color-scheme", value: "light" }] });
  await send("Page.navigate", { url: page });
  await until(() => document.querySelector("#drawing svg"));
  await analysed();
  await click("#new");
  await awayWithMouse();
  await analysed();
  await shot("1-new", { around: ["body > header", "#blocks .blocks-bar"], marks: ["#new", template], margin: 12 });
  await add(2, "phone");
  await add(3, "mail", "mail");
  await add(4, "bank", "bank");
  await add(5, "other", "shop");

  // the finished drawing
  writeFileSync(join(import.meta.dirname, "my-accounts.svg"), await run(() => {
    const svg = document.querySelector("#drawing svg").cloneNode(true);
    const { width, height } = svg.viewBox.baseVal;
    svg.setAttribute("width", `${width}pt`); // not as zoomed on the page
    svg.setAttribute("height", `${height}pt`);
    svg.removeAttribute("style");
    return new XMLSerializer().serializeToString(svg) + "\n";
  }));

  // what the README says about the result
  assert.deepEqual(await attackers(), {
    simswap: "mail, shop", remote: "mail, bank, shop", "thief-phone": "mail, shop", "thief-id": "bank", phisher: "shop", guesser: "nothing" });
  await size(...WINDOW);
  const table = ["#attackers-table"];
  await run(() => document.querySelector("#attackers-table").scrollIntoView({ block: "center" }));
  await shot("6-attackers", { around: table, margin: 8 });

  await size(...LARGE);
  await run(() => scrollTo(0, 0));
  const reset = '[data-account="mail"] .way:has([aria-label="Remove sim from this way"])';
  await run((s) => document.querySelector(s).scrollIntoView({ block: "center" }), reset);
  await point(`${reset} .way-toggle`);
  await shot("7-switch-off", { around: ['[data-account="mail"]'], marks: [`${reset} .way-toggle`], margin: 8 });
  await click(`${reset} .way-toggle`);
  await awayWithMouse();
  await analysed();
  await shot("7-switched-off", { around: ['[data-account="mail"]'], margin: 8 });
  const after = await attackers();
  assert.deepEqual([after["thief-phone"], after.simswap], ["nothing", "nothing"]);
  await size(...WINDOW);
  await run(() => document.querySelector("#attackers-table").scrollIntoView({ block: "center" }));
  await shot("8-attackers-after", { around: table, margin: 8 });
  assert.match(await run(() => [...document.querySelectorAll("#accounts tr")].find((r) => r.cells[0].textContent === "mail").cells[2].textContent),
    /codes_mail \+ phone(?! \+)/);
  console.log(`docs/walkthrough: done`);
} finally {
  browser.removeAllListeners("exit");
  const ended = new Promise((r) => browser.on("exit", r));
  browser.kill();
  await ended;
  rmSync(profile, { recursive: true, force: true, maxRetries: 5 });
}
