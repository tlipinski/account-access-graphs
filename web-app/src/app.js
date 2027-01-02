import workerSource from "../build/worker.bundle.txt";
import { el } from "./dom.js";
import { ui } from "./ui.js";
import { openAddDialog } from "./form.js";
import { graphInfo } from "./templates.js";
import { createDoc } from "./doc.js";
import { createBlocks } from "./blocks.js";
import { createHandles } from "./resize.js";
import { addAddition, emptyGraph, forAnalysis, fromJson, toJson } from "./graph.js";
import bank from "../../haskell/examples/bank.json";
import personal from "../../haskell/examples/personal.json";
import manager from "../../haskell/examples/manager.json";
import phone from "../../haskell/examples/phone.json";

// the examples, as their files
const EXAMPLES = Object.fromEntries(Object.entries({ personal, manager, phone, bank })
  .map(([name, graph]) => [name, JSON.stringify(graph)]));
const TIME_LIMIT = 10_000; // ms for one analysis; bases can grow exponentially
const DEBOUNCE = 200;

const $ = (id) => document.getElementById(id);
const drawing = $("drawing"), status = $("status");

let fileName = ""; // what Save calls the file: a name.json
let savedText = "";
let currentExample = ""; // the example shown, or ""
let graph = emptyGraph();
let svgText = null; // the current drawing, null while the source has errors
let zoom = null; // null: fit to the panel
let lastGood = null; // the last analysis without errors, for the Add dialog
let hasErrors = false;

// ---------------------------------------------------------------- worker

const workerUrl = URL.createObjectURL(new Blob([workerSource], { type: "text/javascript" }));
let worker, ready, busy, queued, timer;

function startWorker() {
  worker = new Worker(workerUrl);
  ready = busy = false;
  worker.onmessage = ({ data }) => {
    if (data.ready) { ready = true; return pump(); }
    clearTimeout(timer);
    busy = false;
    // skip an answer that newer input has already replaced
    if (!queued) data.crash ? fail(`Something went wrong: ${data.crash}`) : show(data);
    pump();
  };
  worker.onerror = (e) => fail(`The analysis could not start: ${e.message ?? "unknown error"}`);
}

function pump() {
  if (!ready || busy || !queued) return;
  busy = true;
  worker.postMessage(queued);
  queued = null;
  timer = setTimeout(() => {
    worker.terminate();
    startWorker();
    if (!queued) fail(`Stopped after ${TIME_LIMIT / 1000} s: this graph has too many combinations to list.`);
  }, TIME_LIMIT);
}

function update() {
  queued = { name: fileName.replace(/\.json$/, ""), source: toJson(forAnalysis(graph)), annotate: $("annotate").checked, up: $("up").checked };
  if (ready) setStatus("Analysing…");
  pump();
}

// ---------------------------------------------------------------- output

function setStatus(text, bad = false) {
  status.textContent = text;
  status.toggleAttribute("data-bad", bad);
}

function fail(message) {
  setStatus(message, true);
  setDrawing(null);
}

function show({ result, svg }) {
  const errors = result.ok ? [] : result.errors;
  hasErrors = !result.ok;
  if (result.ok) lastGood = result;
  blocks.render(graph, lastGood, !result.ok);
  $("errors").replaceChildren(...errors.map(errorItem));
  if (!result.ok) {
    setStatus(errors.length === 1 ? "1 error; the drawing is the last good one" : `${errors.length} errors; the drawing is the last good one`, true);
    return setDrawing(null);
  }
  setStatus("");
  setDrawing(svg);
  report(result);
}

function errorItem({ line, message }) {
  return el("li", { className: "mb-[3px] border-l-3 border-bad bg-bad-soft px-2 py-[3px] text-bad wrap-anywhere" }, line ? `Line ${line}: ${message}` : message);
}

/** With null, the last good drawing and report stay, faded. */
function setDrawing(svg) {
  svgText = svg;
  $("save-svg").disabled = !svg;
  drawing.toggleAttribute("data-stale", !svg);
  document.querySelector(".report").style.opacity = svg ? "" : ".35";
  if (!svg) return;
  const parsed = new DOMParser().parseFromString(svg, "image/svg+xml").documentElement;
  drawing.replaceChildren(document.importNode(parsed, true));
  applyZoom();
}

function applyZoom() {
  const svg = drawing.querySelector("svg");
  if (!svg) return;
  const { width, height } = svg.viewBox.baseVal;
  // measure the panel without the scrollbars the old size may need
  if (zoom === null) svg.setAttribute("height", 0), svg.setAttribute("width", 0);
  const scale = zoom ?? fitScale(width, height);
  svg.setAttribute("width", width * scale);
  svg.setAttribute("height", height * scale);
  // Once zoomed, room around the drawing, so that zooming can keep any of
  // its points under the mouse pointer, also near the edges.
  svg.style.margin = zoom === null ? "" : `${drawing.offsetHeight / 2}px ${drawing.offsetWidth / 2}px`;
  updatePannable();
}

// The panel changes with the window and the handles. Once zoomed, the middle
// of the panel stays on the same point: applyZoom's margins are half of it.
new ResizeObserver(applyZoom).observe(drawing);
createHandles({
  main: document.querySelector("main"), cards: document.querySelector("main > .edit"),
  drawing: document.querySelector("main > .view"), width: $("resize-width"), height: $("resize-height"),
});

/** The drawing can be dragged when it does not fit into the panel. */
function updatePannable() {
  drawing.toggleAttribute("data-pannable",
    drawing.scrollWidth > drawing.clientWidth || drawing.scrollHeight > drawing.clientHeight);
}

// Drag the drawing with any mouse button. The right button works as in
// draw.io, so the drawing has no context menu; a touch screen scrolls it
// natively.
let menuBlockedUntil = 0;
drawing.addEventListener("mousedown", (e) => {
  const box = drawing.getBoundingClientRect();
  const onScrollbar = e.clientX - box.left >= drawing.clientLeft + drawing.clientWidth
    || e.clientY - box.top >= drawing.clientTop + drawing.clientHeight;
  if (e.button > 2 || onScrollbar) return;
  e.preventDefault(); // no text selection, no middle-button autoscroll
  const start = { x: e.clientX, y: e.clientY, left: drawing.scrollLeft, top: drawing.scrollTop };
  drawing.toggleAttribute("data-dragging", true);
  const move = (m) => {
    drawing.scrollLeft = start.left - (m.clientX - start.x);
    drawing.scrollTop = start.top - (m.clientY - start.y);
  };
  const end = () => {
    drawing.toggleAttribute("data-dragging", false);
    // on Windows the context menu opens after the button is released,
    // possibly outside the drawing
    menuBlockedUntil = performance.now() + 500;
    removeEventListener("mousemove", move);
    removeEventListener("mouseup", end);
    removeEventListener("blur", end);
  };
  addEventListener("mousemove", move);
  addEventListener("mouseup", end);
  addEventListener("blur", end);
});
addEventListener("contextmenu", (e) => {
  if (drawing.contains(e.target) || performance.now() < menuBlockedUntil) e.preventDefault();
});

const fitScale = (w, h) => Math.min(1.6, drawing.clientWidth / w, drawing.clientHeight / h);

/** Zoom so that the point at (x, y) on the screen stays where it is; by
 * default the middle of the panel. */
function zoomBy(factor, x, y) {
  const svg = drawing.querySelector("svg");
  if (!svg) return;
  if (x === undefined) {
    const box = drawing.getBoundingClientRect();
    [x, y] = [box.left + drawing.clientWidth / 2, box.top + drawing.clientHeight / 2];
  }
  const before = svg.getBoundingClientRect();
  const fx = (x - before.left) / before.width, fy = (y - before.top) / before.height;
  const { width, height } = svg.viewBox.baseVal;
  zoom = Math.min(6, Math.max(0.1, (zoom ?? fitScale(width, height)) * factor));
  applyZoom();
  const after = svg.getBoundingClientRect();
  drawing.scrollLeft += after.left + fx * after.width - x;
  drawing.scrollTop += after.top + fy * after.height - y;
}

// Ctrl + wheel zooms at the mouse pointer. Browsers also send a pinch on a
// touchpad this way.
drawing.addEventListener("wheel", (e) => {
  if (!e.ctrlKey) return;
  e.preventDefault(); // instead of zooming the whole page
  const pixels = e.deltaY * [1, 16, 400][e.deltaMode];
  zoomBy(Math.exp(-Math.max(-300, Math.min(300, pixels)) * 0.002), e.clientX, e.clientY);
}, { passive: false });

function report({ accounts, credentials, attackers }) {
  const none = () => el("span", { className: ui.none }, "nothing");
  $("no-attackers").hidden = attackers.length > 0;
  $("attackers-table").hidden = attackers.length === 0;
  $("attackers").replaceChildren(...attackers.map((a) => el("tr", {},
    el("td", {}, el("div", {}, a.name), el("div", { className: ui.none }, `${a.from ?? "holds"}: ${a.holds.join(", ")}`)),
    el("td", {}, a.getsInto.join(", ") || none()),
    el("td", {}, ...(a.backdoors.length
      ? [el("div", { className: ui.recovery }, a.backdoors.join(", ")),
         el("div", { className: ui.none }, "how:"),
         ...a.recoveryUsed.map((r) => el("div", {}, `recovers ${r.target} with ${r.sources.join(" + ")}`))]
      : [none()])))));

  $("credentials").replaceChildren(...credentials.map((c) => el("tr", {},
    el("td", {}, c.name),
    el("td", { className: ui.recovery }, c.opens.join(", ") || none()),
    el("td", { className: ui.caution }, c.locksOut.join(", ") || none()))));

  $("takeovers").replaceChildren(...accounts.map((a) => {
    const login = a.takeover.filter((x) => !a.takeoverViaRecovery.includes(x));
    return el("tr", {},
      el("td", {}, a.name),
      el("td", {}, login.join(", ") || none()),
      el("td", { className: ui.recovery }, a.takeoverViaRecovery.join(", ") || none()));
  }));

  const sets = (base, className = "") => base.map((s) => el("div", { className }, s.join(" + ")));
  $("accounts").replaceChildren(...accounts.map((a) => {
    const key = (s) => JSON.stringify(s);
    const recovery = new Set(a.viaRecovery.map(key));
    const login = a.access.filter((s) => !recovery.has(key(s)));
    const ways = [...sets(login), ...a.viaRecovery.map((s) => el("div", {},
      `${s.join(" + ")} `, el("span", { className: ui.recoveryLabel }, "recovery")))];
    const lockout = a.access.length ? sets(a.lockout) : [];
    if (a.backdoorFor.length) {
      ways.push(el("div", { className: ui.backdoor },
        el("span", { className: ui.backdoorLabel }, "Backdoor for"), ` ${a.backdoorFor.join(", ")}`));
    }
    for (const e of a.enoughAlone) {
      ways.push(el("div", { className: ui.caution }, `${e.vertex} alone is enough (adds nothing: ${e.addsNothing.join(", ")})`));
    }
    if (a.recoveryRedundant && a.access.length) {
      lockout.push(el("div", { className: ui.caution }, "Its recovery adds ways in but protects against no loss."));
    }
    return el("tr", {},
      el("td", {}, a.name),
      el("td", {}, ...(ways.length ? ways : [el("span", { className: ui.none }, "no way in from what you hold")])),
      el("td", {}, ...lockout));
  }));
}



// ---------------------------------------------------------------- input

const isDirty = () => doc.text !== savedText;
const mayDiscard = () => !isDirty() || confirm("Discard the changes to the current graph?");

/** Opens a graph file. False if it cannot be read. */
function load(name, text, example = "") {
  let g;
  try {
    g = fromJson(text);
  } catch (e) {
    alert(`${name} cannot be opened: ${e.message}.`);
    return false;
  }
  fileName = name.replace(/\.json$/i, "") + ".json";
  lastGood = null; // so that the blocks show no analysis of the old graph
  doc.load(toJson(g));
  savedText = doc.text;
  $("blocks").querySelector(".blocks-list").scrollTop = 0;
  zoom = null;
  $("example").value = example;
  currentExample = example;
  return true;
}

function download(name, type, text) {
  const url = URL.createObjectURL(new Blob([text], { type }));
  el("a", { href: url, download: name }).click();
  setTimeout(() => URL.revokeObjectURL(url), 10_000);
}

let debounce;
const doc = createDoc(() => {
  graph = fromJson(doc.text);
  blocks.render(graph, lastGood, hasErrors);
  clearTimeout(debounce);
  debounce = setTimeout(update, DEBOUNCE);
});
const blocks = createBlocks($("blocks"), {
  apply: (g) => doc.replace(toJson(g)),
  undo: () => doc.undo(),
  redo: () => doc.redo(),
  template: openTemplate,
});
// for the browser tests
$("blocks").aag = { get json() { return doc.text; }, get graph() { return graph; } };
$("annotate").addEventListener("change", update);
for (const id of ["up", "across"]) $(id).addEventListener("change", () => {
  zoom = null; // the drawing gets another shape
  update();
});

$("example").append(
  el("option", { value: "", hidden: true }, "—"),
  ...Object.keys(EXAMPLES).map((name) => el("option", { value: name }, name)));
$("example").addEventListener("change", ({ target }) => {
  const before = currentExample;
  if (!mayDiscard() || !load(target.value, EXAMPLES[target.value], target.value)) target.value = before;
});

function openTemplate() {
  openAddDialog(graphInfo(lastGood), (addition) => {
    doc.replace(toJson(addAddition(graph, addition)));
    blocks.reveal(addition.things[0].name);
  }, hasErrors);
}

$("new").onclick = () => { if (mayDiscard()) load("graph.json", toJson(emptyGraph())); };
$("open").onclick = () => $("file").click();
$("file").addEventListener("change", async ({ target }) => {
  const file = target.files[0];
  if (file && mayDiscard()) load(file.name, await file.text());
  target.value = ""; // so that the same file can be opened again
});
$("save").onclick = () => {
  download(fileName, "application/json", doc.text);
  savedText = doc.text;
};
$("save-svg").onclick = () => download(fileName.replace(/\.\w+$/, "") + ".svg", "image/svg+xml", svgText);

// Not kept: the page stores nothing (see the header). Without a choice, the
// theme is the system's.
$("theme").onchange = ({ target }) => { document.documentElement.dataset.theme = target.value; };

$("licences").onclick = () => $("licences-dialog").showModal();
$("licences-close").onclick = () => $("licences-dialog").close();

$("zoom-in").onclick = () => zoomBy(1.25);
$("zoom-out").onclick = () => zoomBy(0.8);
$("zoom-fit").onclick = () => { zoom = null; applyZoom(); };
new ResizeObserver(applyZoom).observe(drawing);
addEventListener("beforeunload", (e) => { if (isDirty()) e.preventDefault(); });

startWorker();
load("personal", EXAMPLES.personal, "personal");
