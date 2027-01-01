// Tests the WebAssembly analysis and the parts that only the web page has.
// Run after build.sh.
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { test } from "node:test";
import { Graphviz } from "@hpcc-js/wasm-graphviz";
import { loadAnalyser } from "./src/analyse.js";
import { bottomToTop } from "./src/layout.js";

process.chdir(import.meta.dirname);
const analyseOnce = await loadAnalyser(readFileSync("build/aag-web.wasm"));
// many tests analyse the same text again; the analysis is a pure function
const analyses = new Map();
const analyse = async (name, source) => {
  const key = name + "\n" + source;
  if (!analyses.has(key)) analyses.set(key, await analyseOnce(name, source));
  return structuredClone(analyses.get(key));
};
const graphviz = await Graphviz.load();

const dir = "../haskell/examples/";
for (const file of readdirSync(dir).filter((f) => f.endsWith(".json"))) {
  test(`${file}: both drawings`, async () => {
    const path = dir + file;
    const result = await analyse(path, readFileSync(path, "utf8"));
    assert.equal(result.ok, true);
    for (const dot of [result.dot, result.plainDot]) assert.match(graphviz.dot(dot, "svg"), /<svg/);
  });
}

test("manager: the drawing from bottom to top", async () => {
  const { dot, plainDot } = await analyse("manager", readFileSync(dir + "manager.json", "utf8"));
  const width = (d) => Number(/<svg width="(\d+)pt"/.exec(graphviz.dot(d, "svg"))[1]);
  for (const d of [dot, plainDot]) assert.ok(width(bottomToTop(d)) < width(d) / 2);
});

test("bank: the report", async () => {
  const { accounts, credentials } = await analyse("bank", readFileSync(dir + "bank.json", "utf8"));
  assert.deepEqual(accounts.find((a) => a.name === "bank"), {
    name: "bank",
    access: [["passport"], ["pwd_mail"], ["phone", "pwd_bank"]],
    viaRecovery: [["passport"], ["pwd_mail"]],
    lockout: [["passport", "phone", "pwd_mail"], ["passport", "pwd_bank", "pwd_mail"]],
    recoveryRedundant: false,
    backdoorFor: ["phisher"],
    enoughAlone: [],
    takeover: [],
    takeoverViaRecovery: [],
  });
  assert.deepEqual(credentials[0], { name: "pwd_mail", opens: ["mail", "bank"], locksOut: ["mail"] });
});

test("phone: the lock screen", async () => {
  const { attackers } = await analyse("phone", readFileSync(dir + "phone.json", "utf8"));
  const thief = attackers.find((a) => a.name === "thief-phone");
  assert.deepEqual(thief.getsInto, ["provider", "mail", "bank", "shop"]);
  // no SMS previews: the SIM comes from the unlocked phone
  const g = JSON.parse(readFileSync(dir + "phone.json", "utf8"));
  const sim = g.things.find((t) => t.name === "sim");
  assert.deepEqual(sim.ways, [{ with: ["phone"] }]);
  sim.ways = [{ with: ["phone_unlocked"] }];
  const after = await analyse("phone", JSON.stringify(g));
  assert.deepEqual(after.attackers.find((a) => a.name === "thief-phone").getsInto, []);
});

test("bank: the attacker", async () => {
  const { attackers } = await analyse("bank", readFileSync(dir + "bank.json", "utf8"));
  assert.deepEqual(attackers, [{
    name: "phisher", from: null, holds: ["pwd_mail", "pwd_bank"], getsInto: ["mail", "bank"], backdoors: ["bank"],
    recoveryUsed: [{ target: "bank", sources: ["mail"] }],
  }]);
});

test("manager: kinds", async () => {
  const { accounts, attackers } = await analyse("manager", readFileSync(dir + "manager.json", "utf8"));
  assert.deepEqual(accounts.map((a) => a.name), ["vault", "mail", "bank", "transfer"]);
  assert.deepEqual(accounts.find((a) => a.name === "transfer").enoughAlone,
    [{ vertex: "sim", addsNothing: ["bank"] }]);
  assert.deepEqual(accounts.find((a) => a.name === "bank").enoughAlone, []);
  assert.deepEqual(accounts.map((a) => [a.name, a.takeover, a.takeoverViaRecovery]), [
    ["vault", [], []], ["mail", ["bank"], ["bank"]], ["bank", [], []], ["transfer", [], []],
  ]);
  assert.deepEqual(attackers.map((a) => [a.name, a.from, a.backdoors]), [
    ["phisher", "gets every password", []],
    ["simswap", "gets every sms", ["mail", "bank", "transfer"]],
    ["remote", "gets every password, sms and secret", ["mail"]],
    ["thief-phone", "steals the device", []],
  ]);
});

test("errors: a line for text that is not JSON, none for what is wrong in the graph", async () => {
  let result = await analyse("a: 1", '{"format": 1,\n "things": [}');
  assert.equal(result.ok, false);
  assert.deepEqual(result.errors.map((e) => e.line), [2]);
  result = await analyse("a: 1", '{"format": 1, "things": [{"name": "a", "kind": "phone"}, {"name": "b", "held": 1}]}');
  assert.deepEqual(result.errors.map((e) => e.line), [null, null]);
  assert.match(result.errors[0].message, /^a: 1: things\[0\] \(a\): unknown kind "phone"/);
});

test("names outside ASCII, quotes and Windows line ends", async () => {
  const file = '{"format": 1, "things": [{"name": "skrzynka", "ways": [{"with": ["hasło\\"1\\\\", "📱"]}]},\r\n'
    + '{"name": "hasło\\"1\\\\", "held": true}, {"name": "📱", "held": true}]}\r\n';
  const result = await analyse('żółć "x"\n', file);
  assert.deepEqual(result.accounts[0].access, [['hasło"1\\', "📱"]]);
  assert.match(graphviz.dot(result.dot, "svg"), /📱/);
});

test("an empty graph", async () => {
  const result = await analyse("empty", '{"format": 1, "things": []}');
  assert.deepEqual([result.ok, result.accounts], [true, []]);
  assert.match(graphviz.dot(result.dot, "svg"), /<svg/);
});

// ---------------------------------------------------------------- files

const T = await import("./src/templates.js");
const G = await import("./src/graph.js");
const examples = readdirSync(dir).filter((f) => f.endsWith(".json")).map((f) => [f, readFileSync(dir + f, "utf8")]);
const kindsOf = (result) => Object.fromEntries(result.kinds.map((k) => [k.name, k.kind]));
const norm = (ds) => ds.map((d) => `${d.target}${d.recovery ? " * " : " <- "}${[...d.sources].sort().join("+")}`).sort();
const defsOf = (result) => norm(result.definitions);
const sameSet = (a, b) => [...a].sort().join("+") === [...b].sort().join("+");

/** The analysis of a graph, which must have no errors. */
async function run(g, label = "") {
  const result = await analyse("g", G.toJson(g));
  assert.deepEqual(result.errors ?? [], [], `${label}\n${G.toJson(g)}`);
  return result;
}

test("Files: the examples are as the page writes them", () => {
  for (const [file, text] of examples) assert.equal(G.toJson(G.fromJson(text)), text, file);
});

const sample = G.canon({
  format: 1,
  description: 'A graph.\n\nWith two paragraphs, "quotes": and a\ttab.',
  things: [
    { name: "bank", kind: "account", description: "Main bank.\nCard in the wallet.", ways: [
      { with: ["pwd", "phone"], note: "app # on the phone" },
      { with: ["pwd"], off: true },
      { with: ["mail"], recovery: true },
      { with: ["passport"], recovery: true, off: true, note: "only at a branch" },
    ] },
    { name: "mail", ways: [{ with: ["pwd"] }] },
    { name: "empty", kind: "account", ways: [] },
    { name: "pwd", kind: "password", held: true, description: "in my head" },
    { name: "my phone", kind: "device", held: true, description: "two\nlines" },
    { name: "passport", held: true, ways: [] },
    { name: "totp", kind: "credential", description: "the app", ways: [{ with: ["my phone"] }, { with: ["pwd"], off: true }] },
    { name: "loose", ways: [] },
  ],
  attackers: [{ name: "thief", description: "Takes\nthe phone.", holds: ["my phone", "loose"] }],
});
sample.things[0].ways[0].with = ["pwd", "my phone"];

test("Files: JSON keeps everything, and the analysis reads it", async () => {
  for (const g of [sample, G.emptyGraph(), ...examples.map(([, text]) => G.fromJson(text))]) {
    assert.deepEqual(G.fromJson(G.toJson(g)), g);
    await run(g);
  }
  const r = await run(sample);
  assert.deepEqual(defsOf(r), ["bank * mail", "bank <- my phone+pwd", "mail <- pwd", "totp <- my phone"]);
  assert.deepEqual(r.init, ["pwd", "my phone", "passport"]);
  assert.deepEqual(kindsOf(r), { pwd: "password", "my phone": "device", totp: "credential" });
  assert.match(G.toJson(sample), /\{"with": \["pwd", "my phone"\], "note": "app # on the phone"\}/);
});

test("Files: what is wrong in a file, for the page and for the analysis", async () => {
  const bad = async (g, pattern) => {
    const text = typeof g === "string" ? g : JSON.stringify(g);
    assert.throws(() => G.fromJson(text), pattern);
    assert.equal((await analyse("bad", text)).ok, false, text);
  };
  await bad("[a]\nb", /not a graph file/);
  await bad({ format: 2, things: [] }, /format 2/);
  await bad({ format: 1, things: [{ name: "a" }, { name: "a" }] }, /a is there twice/);
  await bad({ format: 1, things: [{ name: "" }] }, /valid name/);
  await bad({ format: 1, things: [{ name: "a", kind: "dog" }] }, /unknown kind/);
  await bad({ format: 1, things: [{ name: "a", ways: [{ with: ["b"] }] }] }, /"b", which is not a thing/);
});

// ---------------------------------------------------------------- Add form

/** Adds a template, with answers changed by `tweak`, and analyses the result. */
async function addTo(g, id, tweak = (a) => a) {
  const info = T.graphInfo(await run(g));
  const addition = T.buildAddition(tweak(T.defaultAnswers(id, info)), info);
  assert.deepEqual(addition.errors, []);
  const after = G.addAddition(g, addition);
  return { g: after, result: await run(after, id) };
}

test("Add: every template on every example keeps what was there", async () => {
  for (const [file, text] of examples) {
    const g = G.fromJson(text);
    const before = await run(g);
    for (const id of Object.keys(T.TEMPLATES)) {
      const { g: after, result } = await addTo(g, id);
      for (const t of g.things) {
        const now = after.things.find((x) => x.name === t.name);
        assert.ok(now, `${file} + ${id}: ${t.name}`);
        assert.deepEqual(now.ways.slice(0, t.ways.length), t.ways, `${file} + ${id}: ${t.name}`);
        assert.equal(now.kind, t.kind);
      }
      assert.ok(result.vertices.length > before.vertices.length, `${file} + ${id}`);
    }
  }
});

test("Add: a graph from scratch", async () => {
  let x = await addTo(G.emptyGraph(), "phone");
  assert.deepEqual(x.g.things.filter((t) => t.held).map((t) => t.name), ["phone", "pin_phone", "finger", "sim"]);
  x = await addTo(x.g, "mail", (a) => ({ ...a, session: "phone_unlocked" }));
  x = await addTo(x.g, "vault");
  x = await addTo(x.g, "bank", (a) => ({
    ...a, keptIn: "vault", transfers: "sim", options: { ...a.options, email: { on: true, pick: "mail" } } }));
  x = await addTo(x.g, "other", (a) => ({
    ...a, samePassword: "pwd_mail", options: { ...a.options, sso: { on: true, pick: "mail" } } }));
  assert.deepEqual(x.result.accounts.map((a) => a.name), ["mail", "vault", "bank", "bank_transfer", "shop"]);
  // "sign in with mail" and "* mail" would be the same way: the login stays
  assert.deepEqual(x.g.things.find((t) => t.name === "shop").ways,
    [{ with: ["pwd_mail"], note: "password" }, { with: ["mail"], note: "sign in with mail" }]);
  const pwdBank = x.g.things.find((t) => t.name === "pwd_bank");
  assert.deepEqual([pwdBank.held, pwdBank.ways], [undefined, [{ with: ["vault"], note: "kept in vault" }]], "a kept password is not held");
  const thief = x.result.attackers.find((a) => a.name === "thief-phone");
  assert.deepEqual(thief.getsInto, ["mail", "bank", "bank_transfer", "shop"]);
  assert.deepEqual(x.result.kinds.filter((k) => k.kind === "password").map((k) => k.name), ["pwd_mail", "pwd_vault", "pwd_bank"]);
});

test("Add: errors", async () => {
  const info = T.graphInfo(await analyse("t", readFileSync(dir + "bank.json", "utf8")));
  const errors = (answers) => T.buildAddition(answers, info).errors;
  const mail = T.defaultAnswers("mail", info);
  assert.equal(mail.name, "mail2");
  assert.deepEqual(errors({ ...mail, name: "mail" }), ["The graph already has mail."]);
  assert.deepEqual(errors({ ...mail, name: "my mail" }), []);
  assert.deepEqual(errors({ ...mail, name: " " }), ["Give it a name."]);
  assert.match(errors({ ...mail, name: "a\nb" })[0], /control characters/);
  const nothing = Object.fromEntries(Object.keys(mail.options).map((o) => [o, { on: false, pick: "" }]));
  assert.deepEqual(errors({ ...mail, options: nothing }), ["Choose at least one way in."]);
});

// ---------------------------------------------------------------- blocks

/** Applies a change and checks that the definitions are what `expect` makes
 * of the old ones (lists of { target, sources, recovery }). */
async function checkChange(file, g, change, expect, label) {
  const before = await run(g, `${file}: before ${label}`);
  const after = await run(change(g), `${file}: ${label}`);
  assert.deepEqual(norm(after.definitions), norm(expect(before.definitions)), `${file}: ${label}`);
  return after;
}
const graphs = examples.map(([file, text]) => [file, G.fromJson(text)]);
const live = (m) => [...m.entities.values()].flatMap((e) => e.ways).filter((w) => !w.off);

test("Blocks: adding and removing sources and ways", async () => {
  for (const [file, g] of graphs) {
    const m = G.view(g);
    const names = [...m.vertices];
    for (const w of live(m).slice(0, 12)) {
      const ways = m.entities.get(w.target).ways;
      const extra = names.find((n) => n !== w.target && !w.sources.includes(n) && !ways.some((o) => sameSet(o.sources, [...w.sources, n])));
      const is = (d) => d.target === w.target && d.recovery === w.recovery && sameSet(d.sources, w.sources);
      const label = `${w.target} ${w.index}`;
      await checkChange(file, g, (x) => G.addSource(x, w, extra),
        (ds) => ds.map((d) => (is(d) ? { ...d, sources: [...d.sources, extra] } : d)), `add ${extra} to ${label}`);
      for (const s of w.sources) {
        const left = w.sources.filter((x) => x !== s);
        const dup = !left.length || ways.some((o) => o !== w && sameSet(o.sources, left));
        const hidden = ways.some((o) => o !== w && o.off && sameSet(o.sources, left));
        await checkChange(file, g, (x) => G.removeSource(x, w, s),
          (ds) => ds.flatMap((d) => (is(d) ? (dup ? [] : [{ ...d, sources: left }]) : [d])), `remove ${s} from ${label}`);
        assert.ok(!hidden || dup);
      }
      for (const s of w.sources) {
        const to = names.find((n) => n !== w.target && !w.sources.includes(n) && !G.replaceRepeats(g, w, s, n));
        if (!to) continue;
        await checkChange(file, g, (x) => G.replaceSource(x, w, s, to),
          (ds) => ds.map((d) => (is(d) ? { ...d, sources: d.sources.map((x) => (x === s ? to : x)) } : d)), `${to} for ${s} in ${label}`);
      }
      await checkChange(file, g, (x) => G.removeWay(x, w), (ds) => ds.filter((d) => !is(d)), `remove ${label}`);
      await checkChange(file, g, (x) => G.setOff(x, w, true), (ds) => ds.filter((d) => !is(d)), `switch off ${label}`);
      await checkChange(file, g, (x) => G.setOff(G.setOff(x, w, true), w, false), (ds) => ds, `switch on ${label}`);
    }
    for (const target of names.slice(0, 10)) {
      const source = names.find((n) => n !== target && !m.entities.get(target).ways.some((o) => sameSet(o.sources, [n])));
      for (const recovery of [false, true]) {
        await checkChange(file, g, (x) => G.addWay(x, target, [source], recovery),
          (ds) => [...ds, { target, sources: [source], recovery }], `way ${source} into ${target} ${recovery}`);
      }
    }
  }
});

test("Blocks: renaming and deleting", async () => {
  for (const [file, g] of graphs) {
    const before = await run(g);
    for (const v of before.vertices.slice(0, 12)) {
      const to = v + "_x";
      const r = (x) => (x === v ? to : x);
      const after = await checkChange(file, g, (x) => G.rename(x, v, to),
        (ds) => ds.map((d) => ({ ...d, target: r(d.target), sources: d.sources.map(r) })), `rename ${v}`);
      assert.deepEqual(after.kinds.map((k) => [k.name, k.kind]), before.kinds.map((k) => [r(k.name), k.kind]));
      assert.deepEqual([...after.init].sort(), before.init.map(r).sort());
      await checkChange(file, g, (x) => G.deleteThing(x, v), (ds) => {
        // the ways without v stay; a way without v that is the same as one of them goes
        const out = ds.filter((d) => d.target !== v && !d.sources.includes(v));
        for (const d of ds) {
          if (d.target === v || !d.sources.includes(v)) continue;
          const sources = d.sources.filter((s) => s !== v);
          if (!sources.length || out.some((o) => o.target === d.target && sameSet(o.sources, sources))) continue;
          out.push({ ...d, sources });
        }
        return out;
      }, `delete ${v}`);
    }
  }
});

test("Blocks: kinds and what you hold", async () => {
  for (const [file, g] of graphs) {
    const before = await run(g);
    for (const t of g.things.slice(0, 8)) {
      for (const k of ["account", undefined, ...G.KINDS]) {
        const after = await run(G.setKind(g, t.name, k), `${file}: ${t.name} -> ${k}`);
        const expected = kindsOf(before);
        if (G.KINDS.includes(k)) expected[t.name] = k; else delete expected[t.name];
        assert.deepEqual(kindsOf(after), expected, `${file}: ${t.name} -> ${k}`);
        assert.deepEqual(defsOf(after), defsOf(before));
      }
      const held = !t.held;
      const after = await run(G.setHeld(g, t.name, held));
      assert.equal(after.init.includes(t.name), held, `${file}: ${t.name}`);
      assert.equal(after.init.length, before.init.length + (held ? 1 : -1));
    }
  }
});

test("Blocks: replacing a thing in one place", () => {
  const thing = (name, kind, ways = []) => ({ name, kind, ways });
  const g = G.canon({
    things: [thing("p", "password"), thing("q", "password"), thing("phone", "device"),
      thing("a", "account", [{ with: ["p", "phone"], recovery: true, note: "n", off: true }, { with: ["q", "phone"] }]),
      thing("b", "account", [{ with: ["p"] }])],
    attackers: [{ name: "thief", holds: ["phone", "q"] }],
  });
  const ways = (x, name) => x.things.find((t) => t.name === name).ways;
  const [first] = G.view(g).entities.get("a").ways;
  // the place, note, sort and switch stay, and so do the other ways
  const h = G.replaceSource(G.addThing(g, "key", "device"), first, "p", "key");
  assert.deepEqual(ways(h, "a"), [{ with: ["key", "phone"], recovery: true, note: "n", off: true }, { with: ["q", "phone"] }]);
  assert.deepEqual(ways(h, "b"), [{ with: ["p"] }]);
  // not one that is there already, nor a way like another
  assert.deepEqual(G.replaceSource(g, first, "p", "phone"), g);
  assert.equal(G.replaceRepeats(g, first, "p", "q"), true);
  assert.deepEqual(G.replaceSource(g, first, "p", "q"), g);
  // what nothing uses any more goes
  const [only] = G.view(h).entities.get("b").ways;
  assert.equal(G.replaceSource(h, only, "p", "q").things.some((t) => t.name === "p"), false);
  assert.deepEqual(G.replaceHold(g, "thief", "phone", "p").attackers[0].holds, ["p", "q"]);
  assert.deepEqual(G.replaceHold(g, "thief", "phone", "q"), g);
});

test("Blocks: what nothing uses goes", () => {
  let g = G.fromJson(readFileSync(dir + "bank.json", "utf8"));
  const bank = G.view(g).entities.get("bank").ways;
  g = G.removeWay(g, bank.find((w) => w.sources.includes("passport")));
  assert.equal(g.things.some((t) => t.name === "passport"), false);
  // the phisher holds pwd_mail: it stays
  g = G.removeSource(g, G.view(g).entities.get("mail").ways[0], "pwd_mail");
  assert.deepEqual(G.view(g).entities.get("mail").ways, []);
  assert.ok(g.things.some((t) => t.name === "pwd_mail"));
  g = G.deleteThing(g, "pwd_bank");
  assert.deepEqual(g.attackers.map((a) => a.holds), [["pwd_mail"]]);
  // an attacker left with nothing stays, in the file too, but is not analysed
  g = G.removeHold(g, "phisher", "pwd_mail");
  assert.deepEqual(g.attackers.map((a) => [a.name, a.holds]), [["phisher", []]]);
  assert.deepEqual(G.fromJson(G.toJson(g)), g);
  assert.deepEqual(G.forAnalysis(g).attackers, []);
  assert.deepEqual(G.addHold(g, "phisher", "phone").attackers[0].holds, ["phone"]);
  assert.deepEqual(g.things.map((t) => t.name), ["mail", "bank", "phone"]);
});

test("Blocks: cards for devices, and every thing can be reached", async () => {
  for (const id of ["phone", "computer"]) {
    const answers = T.defaultAnswers(id, T.graphInfo(null));
    const addition = T.buildAddition(answers, T.graphInfo(null));
    assert.equal(addition.things[0].name, answers.name); // the page scrolls to its card
    const { others } = G.view(G.addAddition(G.emptyGraph(), addition));
    assert.deepEqual(others, [{ name: answers.name, parts: id === "phone" ? ["phone_unlocked", "sim"] : ["laptop_unlocked"] }]);
  }
  const check = (g, label) => {
    const m = G.view(g), seen = new Set();
    const see = (n) => {
      if (seen.has(n)) return;
      seen.add(n);
      m.entities.get(n).ways.forEach((w) => w.sources.forEach(see));
    };
    [...m.accounts, ...m.others.flatMap((c) => [c.name, ...c.parts]), ...m.attackers.flatMap((a) => a.holds)].forEach(see);
    assert.deepEqual([...m.vertices].filter((n) => !seen.has(n)), [], label);
  };
  const { g: phone } = await addTo(G.emptyGraph(), "phone");
  for (const [file, g] of [...graphs, ["phone template", phone]]) {
    check(g, file);
    for (const t of g.things) {
      check(G.deleteThing(g, t.name), `${file} without ${t.name}`);
      for (const k of ["account", undefined, "credential"]) check(G.setKind(g, t.name, k), `${file}: ${t.name} -> ${k}`);
    }
  }
  // a device without a template
  let own = G.addThing(G.emptyGraph(), "tablet", "device");
  assert.deepEqual(G.view(own).others, [{ name: "tablet", parts: [] }]);
  assert.deepEqual((await run(own)).init, ["tablet"]);
  own = G.addUnlock(G.addThing(own, "pin", "secret"), "tablet", "pin");
  assert.deepEqual(G.view(own).others, [{ name: "tablet", parts: ["tablet_unlocked"] }]);
  assert.ok((await run(own)).vertices.includes("tablet_unlocked"));
  own = G.removeWay(own, G.view(own).entities.get("tablet_unlocked").ways[0]);
  assert.deepEqual(own.things.map((t) => t.name), ["tablet"]);
  // a password on its own has a card, and stays until something has used it
  let alone = G.addThing(G.addThing(own, "pwd", "password"), "shop", "account");
  assert.deepEqual(G.view(alone).others.at(-1), { name: "pwd", parts: ["pwd"] });
  alone = G.deleteThing(alone, "tablet");
  assert.deepEqual(alone.things.map((t) => t.name), ["pwd", "shop"]);
  alone = G.addWay(alone, "shop", ["pwd"], false);
  assert.deepEqual(G.view(alone).others, []);
  alone = G.removeWay(alone, G.view(alone).entities.get("shop").ways[0]);
  assert.deepEqual(alone.things.map((t) => t.name), ["shop"]);
  // a cycle that nothing else uses
  const cycle = G.canon({ things: [["a", "b"], ["b", "a"]].map(([name, s]) => ({ name, kind: "secret", ways: [{ with: [s] }] })) });
  assert.deepEqual(G.view(cycle).others, [{ name: "a", parts: ["a"] }]);
});

test("Blocks: accounts and attackers", async () => {
  let g = G.fromJson(readFileSync(dir + "bank.json", "utf8"));
  g = G.addAccount(g, "shop");
  assert.ok((await run(g)).vertices.includes("shop"));
  g = G.addThing(g, "pwd_shop", "password");
  g = G.addWay(g, "shop", ["pwd_shop"], false);
  g = G.addWay(g, "shop", ["mail"], true);
  assert.deepEqual(g.things.find((t) => t.name === "shop").ways, [{ with: ["pwd_shop"] }, { with: ["mail"], recovery: true }]);
  assert.ok((await run(g)).init.includes("pwd_shop"));
  g = G.addAttacker(g, "thief", "phone");
  g = G.addHold(g, "thief", "passport");
  let r = await run(g);
  assert.deepEqual(r.attackers.find((a) => a.name === "thief").holds, ["phone", "passport"]);
  g = G.renameAttacker(g, "thief", "burglar");
  g = G.removeHold(g, "burglar", "phone");
  r = await run(g);
  assert.deepEqual(r.attackers.find((a) => a.name === "burglar").holds, ["passport"]);
  g = G.removeHold(g, "burglar", "passport");
  assert.deepEqual(g.attackers.find((a) => a.name === "burglar").holds, []);
  r = await run(G.forAnalysis(g));
  assert.equal(r.attackers.some((a) => a.name === "burglar"), false);
  g = G.deleteAttacker(g, "burglar");
  g = G.deleteAttacker(g, "phisher");
  r = await run(g);
  assert.deepEqual(r.attackers.filter((a) => a.from === null), []);
  assert.deepEqual(g.attackers, []);
});

test("Blocks: notes and descriptions stay in the file", async () => {
  for (const [file, g0] of graphs) {
    let g = g0;
    for (const w of live(G.view(g0)).slice(0, 10)) g = G.setNote(g, w, `a note # on ${w.target}`);
    for (const t of g0.things.slice(0, 10)) g = G.setDescription(g, t.name, `About ${t.name}.\n\nSecond paragraph.`);
    for (const a of g0.attackers) g = G.setAttackerDescription(g, a.name, `About ${a.name}`);
    g = G.setGraphDescription(g, "The graph");
    const back = G.fromJson(G.toJson(g));
    assert.deepEqual(back, g, file);
    assert.equal(back.description, "The graph");
    assert.equal(back.things[0].description, `About ${g0.things[0].name}.\n\nSecond paragraph.`);
    assert.deepEqual(defsOf(await run(g)), defsOf(await run(g0)), file);
    // an empty one goes
    const w = live(G.view(g))[0];
    assert.equal(G.setNote(g, w, " ").things.find((t) => t.name === w.target).ways[w.index].note, undefined);
  }
});

// ---------------------------------------------------------------- history

test("History: undo and redo", async () => {
  const { createDoc } = await import("./src/doc.js");
  let changes = 0;
  const doc = createDoc(() => changes++);
  doc.load("a\r\nb");
  assert.equal(doc.text, "a\nb");
  doc.replace("a\nb\nc");
  doc.replace("a\nb\nc"); // no change, no step
  doc.replace("x");
  doc.undo();
  assert.equal(doc.text, "a\nb\nc");
  doc.undo();
  doc.undo(); // nothing more to undo
  assert.equal(doc.text, "a\nb");
  doc.redo();
  assert.equal(doc.text, "a\nb\nc");
  doc.replace("y"); // a new step drops what redo had
  doc.redo();
  assert.equal(doc.text, "y");
  doc.load("new");
  doc.undo(); // a new file has no history
  assert.equal(doc.text, "new");
  assert.equal(changes, 8);
});
