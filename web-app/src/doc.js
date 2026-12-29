// The graph file as text, with its own undo history: every click in the
// blocks is one step.
const LIMIT = 500;

export function createDoc(onChange) {
  let text = "", past = [], future = [];
  const set = (t) => { text = t; onChange(); };
  return {
    get text() { return text; },
    /** A new file: no history. Line ends become \n. */
    load(t) { past = []; future = []; set(t.replace(/\r\n?/g, "\n")); },
    replace(t) {
      if (t === text) return;
      past.push(text);
      if (past.length > LIMIT) past.shift();
      future = [];
      set(t);
    },
    undo() { if (past.length) { future.push(text); set(past.pop()); } },
    redo() { if (future.length) { past.push(text); set(future.pop()); } },
  };
}
