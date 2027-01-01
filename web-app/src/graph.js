// The graph as the page keeps it and saves it: JSON, the format that
// ../haskell/src/AccountGraphFile.hs reads (see there). The blocks change
// it with the functions below. Pure functions, no DOM.
//
//   {
//     "format": 1,
//     "description": "…",
//     "things": [
//       { "name": "bank", "kind": "account", "description": "…",
//         "ways": [{ "with": ["pwd_bank", "phone"], "note": "…" },
//                  { "with": ["mail"], "recovery": true },
//                  { "with": ["passport"], "recovery": true, "off": true }] },
//       { "name": "pwd_bank", "kind": "password", "held": true }
//     ],
//     "attackers": [{ "name": "thief", "description": "…", "holds": ["phone"] }]
//   }
//
// A thing is an account, a kind of credential or nothing in particular.
// Its ways are the ways into it: all of `with` together. A way that is off
// stays in the file but not in the analysis. `held`: you hold it at the
// start (V_init). Optional fields are left out when they are empty or
// false, so that two equal graphs are equal objects.
import { validName } from "./templates.js";

export const FORMAT = 1;
/** What a thing can be besides an account. */
export const KINDS = ["password", "sms", "secret", "device", "credential"];

export const emptyGraph = () => ({ format: FORMAT, things: [], attackers: [] });

/** An account: what has its own card. A thing without a kind but with ways
 * in counts as one, as it does in the analysis. */
export const isAccount = (t) => t.kind === "account" || (!t.kind && t.ways.length > 0);

const key = (names) => [...names].sort().join("+");

// ---------------------------------------------------------------- files

/** The canonical form: known fields only, empty ones left out (but every
 * thing has `ways` and every attacker `holds`). */
export function canon(g) {
  const opt = (o, k, v) => { if (v) o[k] = v; return o; };
  const out = opt({ format: FORMAT }, "description", g.description?.trim());
  out.things = g.things.map((t) => {
    const o = opt(opt(opt({ name: t.name }, "kind", t.kind), "held", !!t.held), "description", t.description?.trim());
    o.ways = (t.ways ?? []).filter((w) => w.with.length).map((w) =>
      opt(opt(opt({ with: [...w.with] }, "recovery", !!w.recovery), "note", w.note?.trim()), "off", !!w.off));
    return o;
  });
  out.attackers = (g.attackers ?? []).map((a) => ({ ...opt({ name: a.name }, "description", a.description?.trim()), holds: [...a.holds] }));
  return out;
}

/** Reads a saved graph. Throws an Error that says what is wrong. */
export function fromJson(text) {
  let data;
  try { data = JSON.parse(text); } catch (e) { throw new Error(`not a graph file (${e.message})`); }
  const fail = (m) => { throw new Error(m); };
  if (!data || typeof data !== "object" || !Array.isArray(data.things)) fail("not a graph file");
  if (data.format !== FORMAT) fail(`a graph file of another version (format ${data.format}), this page reads format ${FORMAT}`);
  const isText = (v) => v === undefined || typeof v === "string";
  const names = new Set();
  for (const t of data.things) {
    if (!t || typeof t.name !== "string" || !validName(t.name)) fail(`a thing without a valid name: ${JSON.stringify(t?.name)}`);
    if (names.has(t.name)) fail(`${t.name} is there twice`);
    names.add(t.name);
    if (t.kind !== undefined && t.kind !== "account" && !KINDS.includes(t.kind)) fail(`${t.name}: unknown kind ${JSON.stringify(t.kind)}`);
    if (!isText(t.description)) fail(`${t.name}: the description is not text`);
    t.ways ??= [];
    if (!Array.isArray(t.ways)) fail(`${t.name}: ways is not a list`);
  }
  for (const t of data.things) {
    for (const w of t.ways) {
      if (!w || !Array.isArray(w.with)) fail(`${t.name}: a way without "with"`);
      for (const n of w.with) if (!names.has(n)) fail(`${t.name}: a way with ${JSON.stringify(n)}, which is not a thing`);
      if (!isText(w.note)) fail(`${t.name}: a note that is not text`);
    }
  }
  data.attackers ??= [];
  const attackers = new Set();
  for (const a of data.attackers) {
    if (!a || typeof a.name !== "string" || !validName(a.name)) fail(`an attacker without a valid name: ${JSON.stringify(a?.name)}`);
    if (attackers.has(a.name)) fail(`the attacker ${a.name} is there twice`);
    attackers.add(a.name);
    if (!Array.isArray(a.holds)) fail(`the attacker ${a.name}: holds is not a list`);
    for (const n of a.holds) if (!names.has(n)) fail(`the attacker ${a.name} holds ${JSON.stringify(n)}, which is not a thing`);
  }
  if (!isText(data.description)) fail("the description is not text");
  return canon(data);
}

/** The file: JSON, with lists and objects that hold no lists of objects
 * on one line if that line is short (as Json.hs `pretty` writes it). */
export function toJson(g) {
  const c = canon(g);
  for (const t of c.things) if (!t.ways.length) delete t.ways;
  return pretty(c, "") + "\n";
}

const isStructure = (x) => x !== null && typeof x === "object";
const flat = (v) => Array.isArray(v) ? `[${v.map(flat).join(", ")}]`
  : isStructure(v) ? `{${Object.entries(v).map(([k, x]) => `${JSON.stringify(k)}: ${flat(x)}`).join(", ")}}`
  : JSON.stringify(v);

function pretty(v, indent) {
  const nested = Array.isArray(v) ? v.some(isStructure)
    : isStructure(v) && Object.values(v).some((x) => Array.isArray(x) ? x.some(isStructure) : isStructure(x));
  if (!isStructure(v) || (!nested && indent.length + flat(v).length <= 100)) return flat(v);
  const inner = indent + "  ";
  if (Array.isArray(v)) return `[\n${v.map((x) => inner + pretty(x, inner)).join(",\n")}\n${indent}]`;
  return `{\n${Object.entries(v).map(([k, x]) => `${inner}${JSON.stringify(k)}: ${pretty(x, inner)}`).join(",\n")}\n${indent}}`;
}

// ---------------------------------------------------------------- reading

/**
 * What the blocks show:
 *
 * - `entities`: Map name -> { name, kind, description, ways }, with ways
 *   { target, index, sources, recovery, note, off };
 * - `vertices`: the names; `accounts`: the names of the accounts, each with
 *   a card; `others`: the other cards (see otherCards);
 * - `held(name)`; `attackers`: [{ name, holds, description }].
 */
export function view(g) {
  const entities = new Map(g.things.map((t) => [t.name, {
    name: t.name, kind: t.kind ?? null, description: t.description ?? "",
    ways: t.ways.map((w, index) => ({ target: t.name, index, sources: w.with, recovery: !!w.recovery, note: w.note ?? "", off: !!w.off })),
  }]));
  const heldSet = new Set(g.things.filter((t) => t.held).map((t) => t.name));
  return {
    entities,
    vertices: new Set(entities.keys()),
    accounts: g.things.filter(isAccount).map((t) => t.name),
    others: otherCards(g),
    held: (n) => heldSet.has(n),
    attackers: g.attackers.map((a) => ({ name: a.name, holds: a.holds, description: a.description ?? "" })),
    description: g.description ?? "",
  };
}

/**
 * The cards besides those of accounts and attackers: [{ name, parts }],
 * where a card shows the ways into each of its parts.
 *
 * - Each device, with what comes from it besides accounts, such as the
 *   unlocked state and the SIM of a phone.
 * - Anything that could not be reached from the other cards: every thing can
 *   be edited, and the card of a block leads only to where it comes from.
 */
function otherCards(g) {
  const things = new Map(g.things.map((t) => [t.name, t]));
  const seen = new Set();
  const see = (name) => {
    if (seen.has(name)) return;
    seen.add(name);
    for (const w of things.get(name).ways) w.with.forEach(see);
  };
  const cards = [];
  const card = (name, parts) => {
    cards.push({ name, parts: things.get(name).ways.length && !parts.includes(name) ? [name, ...parts] : parts });
    [name, ...parts].forEach(see);
  };
  g.things.filter(isAccount).forEach((t) => see(t.name));
  g.attackers.forEach((a) => a.holds.forEach(see));
  for (const d of g.things.filter((t) => t.kind === "device")) {
    const parts = g.things.filter((t) => t !== d && !isAccount(t) && t.ways.some((w) => w.with.includes(d.name)));
    card(d.name, parts.map((t) => t.name));
  }
  // first what nothing comes from, since its card leads to its sources
  const sources = new Set(g.things.flatMap((t) => t.ways.flatMap((w) => w.with)));
  for (const t of [...g.things.filter((x) => !sources.has(x.name)), ...g.things]) if (!seen.has(t.name)) card(t.name, [t.name]);
  return cards;
}

// ---------------------------------------------------------------- changes

// Every change takes a graph and gives a new one; the old one stays as it
// was, for undo.

const change = (g, f) => {
  const out = structuredClone(g);
  f(out);
  return canon(out);
};
const find = (g, name) => g.things.find((t) => t.name === name);
const wayOf = (g, way) => find(g, way.target).ways[way.index];

/** Is there another way into the target with these sources? */
const duplicate = (t, index, sources) => t.ways.some((w, i) => i !== index && key(w.with) === key(sources));

/** After a change: a thing that nothing uses any more, which is no account
 * or device and has no ways in, goes.
 * What had no use or ways `before` the change either stays: it was just
 * added. */
function tidy(g, before) {
  const usedIn = (x) => new Set([...x.things.flatMap((t) => t.ways.flatMap((w) => w.with)), ...x.attackers.flatMap((a) => a.holds)]);
  const used = usedIn(g), usedBefore = usedIn(before);
  const unusedBefore = new Set(before.things.filter((t) => !usedBefore.has(t.name) && !t.ways.length).map((t) => t.name));
  g.things = g.things.filter((t) => used.has(t.name) || unusedBefore.has(t.name) || isAccount(t) || t.kind === "device" || t.ways.length);
}

export const addSource = (g, way, name) => change(g, (o) => {
  const w = wayOf(o, way);
  if (!w.with.includes(name) && !duplicate(find(o, way.target), way.index, [...w.with, name])) w.with.push(name);
});

/** Takes a source out of a way; a way without sources goes, and so does one
 * that would be the same as another. */
export const removeSource = (g, way, name) => change(g, (o) => {
  const t = find(o, way.target);
  const sources = t.ways[way.index].with.filter((s) => s !== name);
  if (sources.length && !duplicate(t, way.index, sources)) t.ways[way.index].with = sources;
  else t.ways.splice(way.index, 1);
  tidy(o, g);
});

/** Would the way be the same as another with `to` in the place of `from`? */
export const replaceRepeats = (g, way, from, to) =>
  duplicate(find(g, way.target), way.index, way.sources.map((s) => (s === from ? to : s)));

/** Puts another thing in the place of a source, in this way only: nothing if
 * the way has that thing already or would be the same as another. */
export const replaceSource = (g, way, from, to) => change(g, (o) => {
  const w = wayOf(o, way);
  if (w.with.includes(to) || replaceRepeats(o, way, from, to)) return;
  w.with = w.with.map((s) => (s === from ? to : s));
  tidy(o, g);
});

export const removeWay = (g, way) => change(g, (o) => {
  find(o, way.target).ways.splice(way.index, 1);
  tidy(o, g);
});

/** Adds a way into a thing, after its others: nothing if it has that way. */
export const addWay = (g, target, sources, recovery) => change(g, (o) => {
  const t = find(o, target);
  if (!duplicate(t, -1, sources)) t.ways.push({ with: [...sources], recovery });
});

export const setNote = (g, way, note) => change(g, (o) => { wayOf(o, way).note = note; });

/** Switches a way off or on; on only if no other way has its sources. */
export const setOff = (g, way, off) => change(g, (o) => {
  const t = find(o, way.target);
  if (off || !t.ways.some((w, i) => i !== way.index && !w.off && key(w.with) === key(t.ways[way.index].with))) t.ways[way.index].off = off;
});

export const addAccount = (g, name) => change(g, (o) => { o.things.push({ name, kind: "account", ways: [] }); });

/** A new thing of a kind; one that is not an account you hold. */
export const addThing = (g, name, kind) => kind === "account" ? addAccount(g, name)
  : change(g, (o) => { o.things.push({ name, kind, held: true, ways: [] }); });

/** The name of a device's unlocked state, as the templates call it. */
export const unlockedName = (device) => `${device}_unlocked`;

/** A device's unlocked state: the device together with what unlocks it. */
export const addUnlock = (g, device, name) => change(g, (o) => {
  o.things.push({ name: unlockedName(device), kind: "credential", description: `${device}, unlocked`, ways: [{ with: [device, name] }] });
});

/** Renames a thing everywhere. */
export const rename = (g, from, to) => change(g, (o) => {
  find(o, from).name = to;
  const swap = (n) => (n === from ? to : n);
  for (const t of o.things) for (const w of t.ways) w.with = w.with.map(swap);
  for (const a of o.attackers) a.holds = a.holds.map(swap);
});

/** Deletes a thing: it, and it from the ways of others (ways left without
 * sources go, and so does one that would be the same as another: ways that
 * do not change stay, of two changed ones the first) and the attackers. */
export const deleteThing = (g, name) => change(g, (o) => {
  o.things = o.things.filter((t) => t.name !== name);
  for (const t of o.things) {
    const unchanged = new Set(t.ways.filter((w) => !w.with.includes(name)).map((w) => key(w.with)));
    t.ways = t.ways.filter((w) => {
      if (!w.with.includes(name)) return true;
      w.with = w.with.filter((s) => s !== name);
      if (!w.with.length || unchanged.has(key(w.with))) return false;
      unchanged.add(key(w.with));
      return true;
    });
  }
  for (const a of o.attackers) a.holds = a.holds.filter((h) => h !== name);
  tidy(o, g);
});

/** Sets the kind: "account", one of KINDS, or null for none. */
export const setKind = (g, name, kind) => change(g, (o) => { find(o, name).kind = kind ?? undefined; });
export const setHeld = (g, name, held) => change(g, (o) => { find(o, name).held = held; });
export const setDescription = (g, name, text) => change(g, (o) => { find(o, name).description = text; });
export const setGraphDescription = (g, text) => change(g, (o) => { o.description = text; });

// ---------------------------------------------------------------- attackers

const attacker = (g, name) => g.attackers.find((a) => a.name === name);

export const addHold = (g, name, thing) => change(g, (o) => {
  const a = attacker(o, name);
  if (!a.holds.includes(thing)) a.holds.push(thing);
});
/** An attacker left with nothing stays, to be given something else. */
export const removeHold = (g, name, thing) => change(g, (o) => {
  const a = attacker(o, name);
  a.holds = a.holds.filter((h) => h !== thing);
  tidy(o, g);
});
/** Puts another thing in the place of one that an attacker holds. */
export const replaceHold = (g, name, from, to) => change(g, (o) => {
  const a = attacker(o, name);
  if (a.holds.includes(to)) return;
  a.holds = a.holds.map((h) => (h === from ? to : h));
  tidy(o, g);
});
/** A new attacker, who holds one thing to begin with. */
export const addAttacker = (g, name, thing) => change(g, (o) => { o.attackers.push({ name, holds: [thing] }); });
export const deleteAttacker = (g, name) => change(g, (o) => {
  o.attackers = o.attackers.filter((a) => a.name !== name);
  tidy(o, g);
});
export const renameAttacker = (g, from, to) => change(g, (o) => { attacker(o, from).name = to; });
export const setAttackerDescription = (g, name, text) => change(g, (o) => { attacker(o, name).description = text; });

/** The graph to analyse: without the attackers who hold nothing (yet), about
 * whom there is nothing to report. */
export const forAnalysis = (g) => ({ ...g, attackers: g.attackers.filter((a) => a.holds.length) });

// ---------------------------------------------------------------- the Add form

/**
 * Puts in what the Add form made (templates.js `buildAddition`): new things
 * come after the others; things that are there already get the new ways
 * (but not one with the same things as theirs) and keep their kind.
 */
export function addAddition(g, addition) {
  return change(g, (o) => {
    for (const t of addition.things) {
      const old = find(o, t.name);
      if (!old) {
        o.things.push(structuredClone(t));
        continue;
      }
      for (const w of t.ways) if (!duplicate(old, -1, w.with)) old.ways.push(structuredClone(w));
      old.kind ??= t.kind;
      if (t.held) old.held = true;
    }
  });
}
