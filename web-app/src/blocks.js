// The block view: a card for each account, with a row of blocks for each way
// in, and cards for devices and for each attacker. Every click makes a new graph
// (graph.js); the view is drawn again from it.
import { el } from "./dom.js";
import { validName } from "./templates.js";
import { EDITABLE, KIND, ui } from "./ui.js";
import * as G from "./graph.js";
import { KINDS } from "./graph.js";

/** A small open hand: you hold it at the start. Drawn inline, since the
 * page loads no images. */
function hand() {
  const ns = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(ns, "svg");
  for (const [k, v] of Object.entries({ viewBox: "0 0 24 24", class: ui.hand, "aria-hidden": "true", fill: "none", stroke: "currentColor",
    "stroke-width": "2.2", "stroke-linecap": "round", "stroke-linejoin": "round" })) svg.setAttribute(k, v);
  for (const d of ["M9 11.5V4.8M12 11V3.6M15 11.5V4.8M18 13V7.4",
    "M18 13v1.5a6.5 6.5 0 0 1-6.5 6.5H11a6 6 0 0 1-4.6-2.2L3.6 15.4a1.6 1.6 0 0 1 2.5-2L9 16V11.5"]) {
    const path = document.createElementNS(ns, "path");
    path.setAttribute("d", d);
    svg.append(path);
  }
  return svg;
}

const BAD_NAME = "A name has no spaces at its ends and no line breaks.";

const KIND_LABELS = { password: "password", sms: "SMS", secret: "secret", device: "device", credential: "other credential" };

/**
 * `apply(graph)` puts a changed graph in (as a step that undo takes back);
 * `undo()`, `redo()`; `template()` opens the Add form.
 */
export function createBlocks(root, { apply, undo, redo, template }) {
  let graph = G.emptyGraph(), info = null, model = G.view(graph);
  const list = el("div", { className: ui.list });
  const banner = el("p", { className: ui.banner, hidden: true });
  const addButton = el("button", { type: "button" }, "+ Add…");
  const fromTemplate = el("button", { type: "button", id: "add" }, "+ From a template…");
  const undoButton = el("button", { type: "button", title: "Undo (Ctrl+Z)" }, "↶ Undo");
  const redoButton = el("button", { type: "button", title: "Redo (Ctrl+Shift+Z)" }, "↷ Redo");
  root.replaceChildren(
    el("div", { className: ui.bar }, addButton, fromTemplate, undoButton, redoButton),
    el("p", { className: ui.legend },
      ...["account", ...KINDS].map((k) => el("span", { className: `${ui.sample} ${KIND[k]}` }, k === "account" ? "account" : KIND_LABELS[k])),
      el("span", { className: `${ui.sample} ${KIND.plain}` }, hand(), "you hold it"),
      " Click a block to change it."),
    banner, list);
  undoButton.onclick = undo;
  redoButton.onclick = redo;
  fromTemplate.onclick = template;
  addButton.onclick = () => askNew(addButton, (name, kind) => {
    apply(G.addThing(graph, name, kind));
    reveal(name);
  });
  root.addEventListener("keydown", (e) => {
    if (e.target.matches("input") || !(e.ctrlKey || e.metaKey)) return;
    const k = e.key.toLowerCase();
    if (k === "z" && !e.shiftKey) { e.preventDefault(); undo(); }
    if ((k === "z" && e.shiftKey) || k === "y") { e.preventDefault(); redo(); }
  });

  // ------------------------------------------------------------ drawing

  let editing = false;

  /** The card added last: { name, at }. It is marked for a moment. */
  let added = null;
  const MARK_TIME = 1200; // ms, as the animation in style.css

  /** Marks the card added last. Each drawing makes new cards (a new analysis
   * draws them too), so the animation goes on from where it was. */
  function markAdded() {
    if (!added) return null;
    const passed = performance.now() - added.at, name = CSS.escape(added.name);
    if (passed >= MARK_TIME) return (added = null);
    const card = list.querySelector(`[data-account="${name}"], [data-thing="${name}"]`);
    card?.classList.add(...ui.added.split(" "));
    card?.style.setProperty("animation-delay", `${-passed}ms`);
    return card;
  }

  /** Shows the card of something just added. */
  function reveal(name) {
    added = { name, at: performance.now() };
    markAdded()?.scrollIntoView({ block: "nearest" });
  }

  function render(textChanged = true) {
    model = G.view(graph);
    const scroll = list.scrollTop;
    list.replaceChildren(
      editable(model.description, {
        look: EDITABLE.graph, placeholder: "✎ what this graph is about", label: "A description of the graph", multiline: true,
        save: (v) => apply(G.setGraphDescription(graph, v)),
      }),
      ...(model.accounts.length ? model.accounts.map(accountCard)
        : [el("p", { className: ui.none }, "No accounts yet. Start with + Add or + From a template.")]),
      ...(model.others.length ? [el("h3", {}, "Devices and other things"), ...model.others.map(otherCard)] : []),
      el("h3", {}, "Attackers"),
      el("p", { className: ui.noneSmall }, "Besides these, kinds bring their own: a phisher gets every password, a SIM swap every SMS, a guesser every secret, a remote attacker all of these together, a thief each device."),
      ...model.attackers.map(attackerCard),
      addAttackerButton());
    list.scrollTop = scroll;
    markAdded();
    // a new analysis does not take away a name being typed in the card
    const active = document.activeElement;
    if (textChanged || !(popover.contains(active) && active.matches("input, textarea"))) popover.refresh?.();
  }

  /** Text that turns into a field when clicked, such as a comment.
   * `save(value)` gets a changed value; Enter saves (Ctrl+Enter in a
   * description), and so does leaving the field; Escape does not. */
  function editable(value, { look, placeholder, label, multiline = false, save }) {
    const shown = el("button", { type: "button", className: value ? look.shown : look.empty, title: label }, value || placeholder);
    shown.onclick = () => {
      editing = true;
      const field = multiline
        ? el("textarea", { className: look.field, value, rows: Math.max(2, value.split("\n").length + 1), ariaLabel: label })
        : el("input", { type: "text", className: look.field, value, ariaLabel: label, spellcheck: true });
      let done = false;
      const finish = (keep) => {
        if (done) return;
        done = true;
        editing = false;
        field.blur(); // render() leaves a popover with a focused field as it is
        if (keep && field.value.trim() !== value.trim()) save(field.value);
        else render(false);
      };
      field.onkeydown = (e) => {
        if (e.key === "Escape") { e.stopPropagation(); finish(false); }
        if (e.key === "Enter" && (!multiline || e.ctrlKey || e.metaKey)) { e.preventDefault(); finish(true); }
      };
      field.onblur = () => finish(true);
      shown.replaceWith(field);
      field.focus();
      if (!multiline) field.select();
    };
    return shown;
  }

  /** A card's header with its description, if it has one: the card that
   * opens from the name in the header adds it. */
  const withDescription = (head, value, what, save) => (value ? [head, description(value, what, save)] : [head]);

  /** The description of an account, attacker or thing. */
  function description(value, what, save, look = EDITABLE.card) {
    return editable(value, {
      look, placeholder: "✎ description", label: `A description of ${what}`, multiline: true, save,
    });
  }

  /** `head`: as the name in a card's header. `replacer(name)`: how to put something else in this chip's place, for
   * its card (see openEntity). */
  function chip(name, { onRemove, removeLabel, replacer, head = false } = {}) {
    const e = model.entities.get(name);
    const kind = model.accounts.includes(name) ? "account" : e?.kind ?? "plain";
    const held = model.held(name);
    const button = el("button", { type: "button", className: head ? ui.headName : ui.chipName, title: held ? "You hold it at the start" : "" },
      ...(held ? [hand()] : []), name);
    button.onclick = () => openEntity(button, name, replacer);
    return el("span", { className: head ? ui.headChip : `${ui.chip} ${KIND[kind]}` }, button,
      ...(onRemove ? [Object.assign(el("button", { type: "button", className: ui.chipRemove, ariaLabel: removeLabel }, "×"), { onclick: onRemove })] : []));
  }

  /** Replacing a thing in one way. It is looked up again each time, since the
   * graph can change (a new name, undo) while the card is open. */
  const wayReplacer = ({ target, index }) => (name) => {
    const w = model.entities.get(target)?.ways[index];
    if (!w?.sources.includes(name)) return null;
    return {
      label: "Replace in this way…",
      title: `Instead of ${name}, in this way into ${target}`,
      allowNew: true,
      exclude: [target, ...w.sources, ...[...model.vertices].filter((n) => G.replaceRepeats(graph, w, name, n))],
      done: (to, kind) => apply(G.replaceSource(withNew(graph, to, kind), w, name, to)),
    };
  };

  /** Replacing a thing that an attacker gets. */
  const holdReplacer = (attacker) => (name) => {
    const a = model.attackers.find((x) => x.name === attacker);
    if (!a?.holds.includes(name)) return null;
    return {
      label: "Replace for this attacker…",
      title: `Instead of ${name}, ${attacker} gets`,
      exclude: a.holds,
      done: (to) => apply(G.replaceHold(graph, attacker, name, to)),
    };
  };

  /** The rows of ways into `target`, of one sort (logins or recovery). */
  function wayRows(target, recovery) {
    const ways = (model.entities.get(target)?.ways ?? []).filter((w) => w.recovery === recovery);
    return ways.map((w) => {
      const add = el("button", { type: "button", className: ui.add, ariaLabel: "Add to this way", title: "Add something this way also needs" }, "+");
      add.onclick = () => pick(add, { exclude: [target, ...w.sources], allowNew: true }, (name, kind) =>
        apply(G.addSource(withNew(graph, name, kind), w, name)));
      const toggle = el("button", { type: "button", className: ui.toggle,
        title: w.off ? "Off: left out of the analysis. Click to count this way again" : "On. Click to keep this way here, but leave it out of the analysis" },
      el("span", { className: ui.knob }), w.off ? "off" : "on");
      toggle.setAttribute("role", "switch");
      toggle.setAttribute("aria-checked", String(!w.off));
      toggle.setAttribute("aria-label", "Count this way in the analysis");
      toggle.onclick = () => apply(G.setOff(graph, w, !w.off));
      const remove = el("button", { type: "button", className: ui.removeWay, title: "Remove this way" }, "×");
      remove.onclick = () => apply(G.removeWay(graph, w));
      const row = el("div", { className: ui.way },
        ...w.sources.flatMap((s, i) => [i ? el("span", { className: ui.and, title: "and: all of these together" }, "&") : "",
          chip(s, { onRemove: () => apply(G.removeSource(graph, w, s)), removeLabel: `Remove ${s} from this way`, replacer: wayReplacer(w) })]),
        add,
        editable(w.note, {
          look: EDITABLE.note, placeholder: "✎ note", label: "A note on this way",
          save: (v) => apply(G.setNote(graph, w, v)),
        }),
        toggle,
        remove);
      row.toggleAttribute("data-off", w.off);
      return row;
    });
  }

  function addWayButton(target, recovery, label) {
    const b = el("button", { type: "button", className: ui.addWay }, label);
    b.onclick = () => pick(b, { exclude: [target], allowNew: true }, (name, kind) =>
      apply(G.addWay(withNew(graph, name, kind), target, [name], recovery)));
    return b;
  }

  function accountCard(name) {
    const report = info?.accounts.find((a) => a.name === name);
    const badges = [];
    if (report && !report.access.length) badges.push(el("span", { className: `${ui.badge} ${ui.none}` }, "no way in from what you hold"));
    if (report?.backdoorFor.length) badges.push(el("span", { className: `${ui.badge} ${ui.recovery}` }, `recovery is a backdoor for ${report.backdoorFor.join(", ")}`));
    for (const e of report?.enoughAlone ?? []) badges.push(el("span", { className: `${ui.badge} ${ui.caution}` }, `${e.vertex} alone is enough`));
    const card = el("article", { className: ui.card },
      ...withDescription(el("header", { className: ui.header }, chip(name, { head: true }), ...badges), model.entities.get(name).description,
        name, (v) => apply(G.setDescription(graph, name, v))),
      el("div", { className: ui.title }, "Sign in with"),
      ...wayRows(name, false),
      addWayButton(name, false, "+ way to sign in"),
      el("div", { className: ui.title }, "Recovery"),
      ...wayRows(name, true),
      addWayButton(name, true, "+ way to recover"));
    card.setAttribute("data-account", name);
    return card;
  }

  /** What a device's card can add: a lock, if it has none yet, and other
   * things that come from it. */
  function deviceButtons(device, parts) {
    const unlock = el("button", { type: "button", className: ui.addWay }, "+ what unlocks it");
    unlock.onclick = () => pick(unlock, { title: `What unlocks ${device}? (PIN, password, fingerprint…)`, exclude: [device], allowNew: true }, (name, kind) =>
      apply(G.addUnlock(withNew(graph, name, kind), device, name)));
    const gives = el("button", { type: "button", className: ui.addWay }, "+ what you get from it");
    gives.onclick = () => pick(gives, { title: `What do you get from ${device}? (SIM, app…)`, exclude: [device, ...parts], allowNew: true }, (name, kind) => {
      const g = withNew(graph, name, kind);
      // a new thing is not held by itself: you get it from the device
      apply(G.addWay(kind ? G.setHeld(g, name, false) : g, name, [device], false));
    });
    const locked = model.vertices.has(G.unlockedName(device)) || parts.some((p) => p.endsWith("_unlocked"));
    return [el("div", { className: ui.deviceButtons }, ...(locked ? [] : [unlock]), gives)];
  }

  /** The card of a device, with the ways into what comes from it (see
   * graph.js `otherCards`). */
  function otherCard({ name, parts }) {
    const isDevice = model.entities.get(name).kind === "device";
    const card = el("article", { className: ui.card },
      ...withDescription(el("header", { className: isDevice ? ui.headerDevice : ui.header }, chip(name, { head: true })), model.entities.get(name).description,
        name, (v) => apply(G.setDescription(graph, name, v))),
      ...parts.flatMap((p) => [
        el("div", { className: ui.title }, ...(p === name ? [] : [chip(p), " "]), p === name ? "Comes from" : "comes from"),
        ...wayRows(p, false),
        addWayButton(p, false, `+ way to get ${p}`),
      ]),
      ...(isDevice ? deviceButtons(name, parts) : []));
    card.setAttribute("data-thing", name);
    return card;
  }

  function attackerCard(a) {
    const report = info?.attackers.find((x) => x.name === a.name);
    const name = el("button", { type: "button", className: ui.attackerName }, a.name);
    name.onclick = () => openAttacker(name, a.name);
    const add = el("button", { type: "button", className: ui.add, ariaLabel: "The attacker also gets", title: "The attacker also gets" }, "+");
    add.onclick = () => pick(add, { exclude: a.holds }, (h) => apply(G.addHold(graph, a.name, h)));
    const remove = el("button", { type: "button", className: ui.attackerRemove, title: "Remove this attacker" }, "×");
    remove.onclick = () => apply(G.deleteAttacker(graph, a.name));
    return el("article", { className: ui.card + " attacker" },
      ...withDescription(el("header", { className: ui.headerAttacker }, name, el("span", { className: ui.attackerGets }, "gets"), remove), a.description,
        a.name, (v) => apply(G.setAttackerDescription(graph, a.name, v))),
      el("div", { className: ui.way },
        ...a.holds.map((h) => chip(h, {
          onRemove: () => apply(G.removeHold(graph, a.name, h)),
          removeLabel: `${a.name} does not get ${h}`,
          replacer: holdReplacer(a.name),
        })),
        add),
      ...(report ? [el("div", { className: ui.attackerResult },
        "Gets into: ", report.getsInto.length ? el("b", {}, report.getsInto.join(", ")) : el("span", { className: ui.none }, "nothing"),
        ...(report.backdoors.length ? [el("span", { className: ui.recovery }, ` (only through recovery: ${report.backdoors.join(", ")})`)] : []))] : []));
  }

  function addAttackerButton() {
    const b = el("button", { type: "button", className: ui.addWay }, "+ Attacker");
    b.onclick = () => pick(b, { title: "What does the attacker get?" }, (h) => {
      let n = 1;
      while (model.attackers.some((a) => a.name === `attacker${n}`)) n++;
      apply(G.addAttacker(graph, `attacker${n}`, h));
    });
    return b;
  }

  /** The graph with a new thing of a kind (no kind: the thing is there);
   * things you can be given (not accounts) are held. */
  const withNew = (g, name, kind) => (kind ? G.addThing(g, name, kind) : g);

  // ------------------------------------------------------------ popovers

  // two layers: a card, and above it a picker (which a card can open)
  const layer = (className) => {
    const p = el("div", { className, hidden: true });
    p.setAttribute("role", "dialog");
    document.body.append(p);
    return p;
  };
  const popover = layer(ui.popover), picker = layer(ui.picker);
  const hide = (p) => { p.hidden = true; p.refresh = null; };
  const close = () => { hide(picker); hide(popover); };
  document.addEventListener("mousedown", (e) => {
    if (!picker.hidden && !picker.contains(e.target)) hide(picker);
    if (!popover.hidden && !popover.contains(e.target) && !picker.contains(e.target)) hide(popover);
  }, true);
  document.addEventListener("keydown", (e) => {
    if (e.key !== "Escape") return;
    if (!picker.hidden) hide(picker); else if (!popover.hidden) hide(popover);
  });

  function open(anchor, draw, p = popover) {
    p.refresh = () => { p.replaceChildren(...draw()); };
    p.refresh();
    p.hidden = false;
    const box = anchor.getBoundingClientRect();
    const width = p.offsetWidth, height = p.offsetHeight;
    const left = Math.min(box.left, innerWidth - width - 8);
    const top = box.bottom + 4 + height > innerHeight ? Math.max(8, box.top - height - 4) : box.bottom + 4;
    p.style.left = `${Math.max(8, left) + scrollX}px`;
    p.style.top = `${top + scrollY}px`;
    p.querySelector("input")?.focus();
  }

  /** Choose a thing: an existing one, or (allowNew) a new one with its
   * kind. `done(name, kind)`, kind only for a new thing. */
  function pick(anchor, { exclude = [], allowNew = false, title = "" }, done) {
    const input = el("input", { type: "text", className: ui.popInput, placeholder: allowNew ? "Name, new or existing" : "Name", spellcheck: false, autocomplete: "off" });
    const results = el("div", { className: ui.results });
    const choose = (name, kind) => { hide(picker); done(name, kind); };
    const fill = () => {
      const q = input.value.trim();
      const names = [...model.vertices].filter((n) => !exclude.includes(n) && n.toLowerCase().includes(q.toLowerCase()));
      const fresh = allowNew && q && validName(q) && !model.vertices.has(q);
      results.replaceChildren(
        ...names.slice(0, 40).map((n) => {
          const c = chip(n);
          c.querySelector(".chip-name").onclick = () => choose(n);
          return c;
        }),
        ...(fresh ? [el("div", { className: ui.pickNew }, `New: ${q}, which is`,
          el("div", { className: ui.kinds }, ...[...KINDS, "account"].map((k) =>
            Object.assign(el("button", { type: "button", className: `${ui.kind} ${KIND[k]}` }, k === "account" ? "an account" : KIND_LABELS[k]),
              { onclick: () => choose(q, k) }))))] : []),
        ...(q && allowNew && !fresh && !names.length ? [el("div", { className: ui.none },
          validName(q) ? "" : BAD_NAME)] : []),
        ...(!names.length && !q ? [el("div", { className: ui.none }, "Type a name.")] : []));
    };
    input.oninput = fill;
    input.onkeydown = (e) => {
      if (e.key !== "Enter") return;
      const first = results.querySelector(".chip-name");
      if (first) choose(first.textContent);
    };
    open(anchor, () => [...(title ? [el("div", { className: ui.popTitle }, title)] : []), input, results], picker);
    fill();
  }

  /** The card of an attacker: the name and the description. */
  function openAttacker(anchor, first) {
    let name = first;
    open(anchor, () => {
      const a = model.attackers.find((x) => x.name === name);
      if (!a) return [el("div", { className: ui.none }, `${name} is gone.`)];
      const input = el("input", { type: "text", className: ui.popInput, value: name, spellcheck: false, autocomplete: "off", ariaLabel: "Name" });
      const problem = el("div", { className: ui.problem });
      input.onkeydown = (e) => {
        if (e.key !== "Enter") return;
        const to = input.value.trim();
        if (to === name) return;
        if (!validName(to)) return (problem.textContent = BAD_NAME);
        if (model.vertices.has(to) || model.attackers.some((x) => x.name === to)) return (problem.textContent = `${to} exists already.`);
        const from = name;
        name = to;
        apply(G.renameAttacker(graph, from, to));
      };
      return [
        el("div", { className: ui.row }, input, el("span", { className: ui.noneSmall }, "Enter renames")),
        problem,
        description(a.description, name, (v) => apply(G.setAttackerDescription(graph, name, v)), EDITABLE.graph),
      ];
    });
  }

  /** Asks what to add and its name: `done(name, kind)`. */
  function askNew(anchor, done) {
    let kind = "account";
    const input = el("input", { type: "text", className: ui.popInput, placeholder: "Name", ariaLabel: "Name", spellcheck: false, autocomplete: "off" });
    const problem = el("div", { className: ui.problem });
    const ok = el("button", { type: "button" }, "Add");
    const kinds = ["account", "password", "device", ...KINDS.filter((k) => k !== "password" && k !== "device")].map((k) => {
      const b = el("button", { type: "button", className: `${ui.kind} ${KIND[k]}`, ariaPressed: String(k === kind) }, k === "account" ? "account" : KIND_LABELS[k]);
      b.onclick = () => {
        kind = k;
        for (const other of kinds) other.ariaPressed = String(other === b);
        input.focus();
      };
      return b;
    });
    const submit = () => {
      const n = input.value.trim();
      if (!validName(n)) return (problem.textContent = n ? BAD_NAME : "Give it a name.");
      if (model.vertices.has(n)) return (problem.textContent = `${n} exists already.`);
      hide(picker);
      done(n, kind);
    };
    ok.onclick = submit;
    input.onkeydown = (e) => { if (e.key === "Enter") submit(); };
    open(anchor, () => [el("div", { className: ui.popTitle }, "What do you want to add?"),
      el("div", { className: ui.kinds, role: "group", ariaLabel: "What it is" }, ...kinds),
      el("div", { className: ui.row }, input, ok), problem], picker);
  }

  /** The card of a thing: its name, kind, whether you hold it, where it
   * comes from, what it opens, who gets it. Opened from a way or an
   * attacker, it can also put something else in its place there. */
  function openEntity(anchor, first, replacer) {
    let name = first;
    const draw = () => {
      const e = model.entities.get(name);
      if (!e) return [el("div", { className: ui.none }, `${name} is gone.`)];
      const isAccount = model.accounts.includes(name);
      const input = el("input", { type: "text", className: ui.popInput, value: name, spellcheck: false, autocomplete: "off", ariaLabel: "Name" });
      const problem = el("div", { className: ui.problem });
      input.onkeydown = (ev) => {
        if (ev.key !== "Enter") return;
        const to = input.value.trim();
        if (to === name) return;
        if (!validName(to)) return (problem.textContent = BAD_NAME);
        if (model.vertices.has(to)) return (problem.textContent = `${to} exists already.`);
        const from = name;
        name = to;
        apply(G.rename(graph, from, to));
      };
      const current = isAccount ? "account" : e.kind;
      const kindButton = (kind, label) => Object.assign(
        el("button", { type: "button", className: `${ui.kind} ${KIND[kind ?? "plain"]}`, ariaPressed: String(current === kind) }, label),
        { onclick: () => apply(G.setKind(graph, name, kind)) });
      const held = el("input", { type: "checkbox", checked: model.held(name) });
      held.onchange = () => apply(G.setHeld(graph, name, held.checked));
      const uses = [...model.entities.values()].flatMap((x) => x.ways).filter((w) => w.sources.includes(name));
      const attackers = (info?.attackers ?? []).filter((a) => a.holds.includes(name) || a.getsInto.includes(name)).map((a) => a.name);
      const remove = el("button", { type: "button", className: ui.danger }, `Delete ${name} everywhere`);
      remove.onclick = () => { close(); apply(G.deleteThing(graph, name)); };
      const replacing = replacer?.(name);
      const replace = el("button", { type: "button" }, replacing?.label ?? "");
      replace.onclick = () => pick(replace, replacing, (to, kind) => { close(); replacing.done(to, kind); });
      return [
        ...(replacing ? [el("div", { className: ui.row }, replace)] : []),
        el("div", { className: ui.row }, input, el("span", { className: ui.noneSmall }, "Enter renames it everywhere")),
        problem,
        el("div", { className: ui.kinds, role: "group", ariaLabel: "What it is" },
          kindButton("account", "account"),
          ...KINDS.map((k) => kindButton(k, KIND_LABELS[k])),
          // a thing with ways in and no kind is an account
          ...(e.ways.length ? [] : [kindButton(undefined, "nothing in particular")])),
        el("label", { className: ui.heldRow }, held, hand(), "You hold it at the start"),
        description(e.description, name, (v) => apply(G.setDescription(graph, name, v)), EDITABLE.graph),
        ...(isAccount ? [el("div", { className: ui.noneSmall }, "Its ways in are on its card.")] : [
          el("div", { className: ui.title }, "Comes from"),
          ...wayRows(name, false),
          addWayButton(name, false, "+ where it comes from"),
        ]),
        el("div", { className: ui.title }, "Used for"),
        uses.length
          ? el("div", { className: `${ui.small} space-y-0.5` }, ...uses.map((w) => el("div", {},
              w.target,
              ...(w.recovery ? [" ", el("span", { className: ui.recoveryLabel }, "recovery")] : []),
              ...(w.sources.length > 1 ? [el("span", { className: ui.none }, ` with ${w.sources.filter((s) => s !== name).join(", ")}`)] : []))))
          : el("div", { className: ui.noneSmall }, "nothing"),
        el("div", { className: ui.title }, "Attackers who get it"),
        el("div", { className: attackers.length ? ui.small : ui.noneSmall }, attackers.join(", ") || "none"),
        el("div", { className: ui.actions }, remove),
      ];
    };
    open(anchor, draw);
  }

  return {
    /** Draws the view for a graph and the last good analysis. */
    render(newGraph, newInfo, errors) {
      // a picker works on the ways of the graph it was opened for
      const changed = newGraph !== graph;
      if (changed) hide(picker);
      graph = newGraph;
      info = newInfo;
      banner.hidden = !errors;
      banner.textContent = errors ? "The analysis found errors (see below), so the drawing is of the last good version." : "";
      // a new analysis waits while a comment is being edited: leaving the
      // field draws the view again
      if (!editing || changed) render(changed);
    },
    close,
    reveal,
  };
}
