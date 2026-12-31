// Analysis and drawing, off the main thread so that a graph with a huge
// access base cannot freeze the page (app.js stops the worker if it hangs).
import { Graphviz } from "@hpcc-js/wasm-graphviz";
import { loadAnalyser } from "./analyse.js";
import { topToBottom } from "./layout.js";
import wasmBytes from "../build/aag-web.wasm";

const ready = Promise.all([loadAnalyser(wasmBytes), Graphviz.load()]);
ready.then(
  () => postMessage({ ready: true }),
  (e) => postMessage({ crash: String(e?.message ?? e) }),
);

onmessage = async ({ data: { name, source, annotate, down } }) => {
  try {
    const [analyse, graphviz] = await ready;
    const result = await analyse(name, source);
    const dot = annotate ? result.dot : result.plainDot;
    const svg = result.ok ? graphviz.dot(down ? topToBottom(dot) : dot, "svg") : null;
    postMessage({ result, svg });
  } catch (e) {
    postMessage({ crash: String(e?.message ?? e) });
  }
};
