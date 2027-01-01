// Templates for the "Add" form: what the Java front end asked in its forms,
// turned into things and ways with the patterns of haskell/README.md. Pure
// functions, no DOM, so that test.mjs can run them.

/** The ways in that an account template can offer (the keys of LOGIN and
 * RECOVERY differ). `pick` names the list
 * that the form shows next to the option (see `choices`). */
export const LOGIN = {
  pwd: { label: "Password" },
  pwd_totp: { label: "Password + code from an authenticator app in", pick: "holder" },
  pwd_sms: { label: "Password + code by SMS to", pick: "number" },
  pwd_key: { label: "Password + security key", pick: "key" },
  pwd_app: { label: "Password + confirmation in its app on", pick: "device" },
  passkey: { label: "Passkey in", pick: "holder" },
  sso: { label: "Sign in with", pick: "account" },
  card: { label: "Card + PIN (card reader)" },
};

export const RECOVERY = {
  email: { label: "Reset link by e-mail to", pick: "account" },
  sms: { label: "Code by SMS to", pick: "number" },
  codes: { label: "Backup codes on paper" },
  questions: { label: "Security questions" },
  id: { label: "Identity document (at a branch or by support)" },
};

/** `on`: the options checked at first. Device templates have no options. */
export const TEMPLATES = {
  mail: {
    label: "E-mail", name: "mail",
    login: ["pwd", "pwd_totp", "pwd_sms", "pwd_key", "passkey"], on: ["pwd_totp"],
    recovery: ["sms", "email", "codes", "questions"], recoveryOn: ["sms", "codes"],
  },
  vault: {
    label: "Password manager", name: "vault", password: "Master password",
    login: ["pwd", "pwd_totp", "pwd_key"], on: ["pwd_totp"],
    recovery: ["codes", "email"], recoveryOn: ["codes"],
  },
  bank: {
    label: "Bank", name: "bank", transfers: true,
    login: ["pwd", "pwd_sms", "pwd_app", "card"], on: ["pwd_sms"],
    recovery: ["id", "email", "sms"], recoveryOn: ["id"],
  },
  other: {
    label: "Other account (shop, social network…)", name: "shop",
    login: ["pwd", "pwd_totp", "pwd_sms", "pwd_key", "passkey", "sso"], on: ["pwd"],
    recovery: ["email", "sms", "codes", "questions"], recoveryOn: ["email"],
  },
  phone: { label: "Phone", name: "phone", device: true, unlock: ["pin", "finger"], sim: true },
  computer: { label: "Computer", name: "laptop", device: true, unlock: ["password"], sim: false },
};

export const UNLOCK = {
  pin: { label: "PIN", vertex: (d) => `pin_${d}`, kind: "secret" },
  pattern: { label: "Pattern", vertex: (d) => `pattern_${d}`, kind: "secret" },
  password: { label: "Password", vertex: (d) => `password_${d}`, kind: "secret" },
  finger: { label: "Fingerprint", vertex: () => "finger", kind: "credential" },
  face: { label: "Face", vertex: () => "face", kind: "credential" },
};

/** A name: any text without line breaks or other control characters, and
 * without spaces at its ends. */
export const validName = (n) => n !== "" && n === n.trim() && !/\p{Cc}/u.test(n);

/** What the graph holds, from the last good analysis (or an empty graph). */
export function graphInfo(result) {
  const kinds = new Map((result?.kinds ?? []).map(({ name, kind }) => [name, kind]));
  return {
    vertices: new Set(result?.vertices ?? []),
    kinds,
    accounts: (result?.accounts ?? []).map((a) => a.name),
    ofKind: (k) => [...kinds].filter(([, kind]) => kind === k).map(([name]) => name),
  };
}

/** The lists next to the options: { value, label, group?, add? }. `add` is
 * for a vertex that is not in the graph yet: [kind, in V_init]. */
export function choices(info) {
  const devices = info.ofKind("device").filter((d) => !d.endsWith("_unlocked"));
  // what runs on a device comes from the unlocked device, if the graph has one
  const onDevice = devices.map((d) => ({
    value: info.vertices.has(`${d}_unlocked`) ? `${d}_unlocked` : d, label: d, group: "Devices" }));
  const newPhone = onDevice.length ? [] : [{ value: "phone", label: "phone (new)", add: ["device", true] }];
  const accounts = info.accounts.map((a) => ({ value: a, label: a, group: "Accounts" }));
  const free = (base) => {
    for (let i = 1; ; i++) {
      const n = i === 1 ? base : base + i;
      if (!info.vertices.has(n)) return n;
    }
  };
  const numbers = info.ofKind("sms").map((n) => ({ value: n, label: n }));
  const key = free("key");
  return {
    device: [...onDevice, ...newPhone],
    holder: [...onDevice, ...newPhone, ...accounts],
    number: numbers.length ? numbers : [{ value: "sim", label: "sim (new)", add: ["sms", true] }],
    key: [{ value: key, label: `${key} (new)`, add: ["device", true] }, ...devices.map((d) => ({ value: d, label: d }))],
    account: info.accounts.map((a) => ({ value: a, label: a })),
    password: info.ofKind("password").map((p) => ({ value: p, label: p })),
  };
}

/** The first answers for a template: what the form shows when it opens. */
export function defaultAnswers(id, info) {
  const t = TEMPLATES[id], c = choices(info);
  const first = (list) => list[0]?.value ?? "";
  let name = t.name;
  for (let i = 2; info.vertices.has(name); i++) name = t.name + i;
  if (t.device) return { template: id, name, unlock: [...t.unlock], sim: t.sim, preview: true };
  const options = {};
  for (const o of [...t.login, ...t.recovery]) {
    const spec = LOGIN[o] ?? RECOVERY[o];
    const pick = spec.pick ? first(c[spec.pick]) : "";
    const on = (t.login.includes(o) ? t.on : t.recoveryOn).includes(o) && (!spec.pick || pick !== "");
    options[o] = { on, pick };
  }
  return { template: id, name, options, keptIn: "", samePassword: "", session: "", transfers: "" };
}

/**
 * What the form adds: things, in the shape of graph.js, with their ways.
 * The first is the new account or device. Things the graph has already are
 * only named, as sources, or get new ways; graph.js `addAddition` puts it
 * all in. Result: { things, init (the new things you hold), kinds ([kind,
 * name] of the new things), errors }.
 */
export function buildAddition(answers, info) {
  const t = TEMPLATES[answers.template];
  const name = answers.name.trim();
  const errors = [];
  if (!name) errors.push("Give it a name.");
  else if (!validName(name)) errors.push("A name cannot have line breaks or other control characters.");
  else if (info.vertices.has(name)) errors.push(`The graph already has ${name}.`);
  const things = new Map();
  const thing = (n) => {
    if (!things.has(n)) things.set(n, { name: n, ways: [] });
    return things.get(n);
  };
  const c = choices(info);
  const known = new Map(Object.values(c).flat().filter((o) => o.add).map((o) => [o.value, o.add]));
  const hold = (v) => { thing(v).held = true; };
  const kind = (k, v) => { thing(v).kind ??= k; };
  // a thing from a list: a new one is held and gets its kind
  const use = (v) => {
    const add = known.get(v);
    if (add && !info.vertices.has(v)) { kind(add[0], v); if (add[1]) hold(v); }
    return v;
  };
  // A way in with the same things as one there already (a passkey and an
  // open session on the same phone; "sign in with mail" and recovery by
  // mail) would repeat it: the first one stays, so logins win over recovery.
  const way = (target, sources, note = "", recovery = false) => {
    const into = thing(target);
    sources.forEach((s) => thing(s));
    const key = [...sources].sort().join("+");
    if (into.ways.some((w) => [...w.with].sort().join("+") === key)) return;
    into.ways.push({ with: sources, ...(recovery ? { recovery } : {}), ...(note ? { note } : {}) });
  };

  if (t.device) {
    const d = name, open = `${d}_unlocked`;
    hold(d); kind("device", d); kind("credential", open);
    thing(open).description = `${d}, unlocked`;
    for (const u of answers.unlock) {
      const v = UNLOCK[u].vertex(d);
      way(open, [d, v], UNLOCK[u].label.toLowerCase());
      if (!info.vertices.has(v)) { hold(v); kind(UNLOCK[u].kind, v); }
    }
    if (!answers.unlock.length) way(open, [d], "no screen lock");
    if (answers.sim) {
      const sim = info.vertices.has("sim") ? `sim_${d}` : "sim";
      hold(sim); kind("sms", sim);
      way(sim, [answers.preview ? d : open], answers.preview ? "SMS previews on the lock screen" : "SMS only when unlocked");
    }
  } else {
    const word = (t.password ?? "Password").toLowerCase();
    kind("account", name);
    let pwd = null;
    const password = () => {
      if (pwd) return pwd;
      if (answers.samePassword) return (pwd = answers.samePassword);
      pwd = `pwd_${name}`;
      kind("password", pwd);
      if (!answers.keptIn) hold(pwd);
      return pwd;
    };
    const on = (o) => answers.options[o]?.on;
    const pick = (o) => {
      const v = answers.options[o].pick;
      if (!v) errors.push(`Choose where for "${(LOGIN[o] ?? RECOVERY[o]).label}".`);
      return use(v);
    };
    const later = [];
    for (const o of t.login.filter(on)) {
      if (o === "pwd") way(name, [password()], word);
      if (o === "pwd_totp") {
        const totp = `totp_${name}`, from = pick(o);
        way(name, [password(), totp], "authenticator app");
        kind("credential", totp);
        later.push(() => way(totp, [from]));
      }
      if (o === "pwd_sms") way(name, [password(), pick(o)], "SMS code");
      if (o === "pwd_key") way(name, [password(), pick(o)], "security key");
      if (o === "pwd_app") way(name, [password(), pick(o)], "confirmation in the app");
      if (o === "passkey") way(name, [pick(o)], "passkey");
      if (o === "sso") { const p = pick(o); way(name, [p], `sign in with ${p}`); }
      if (o === "card") {
        const card = `card_${name}`, pin = `pin_${card}`;
        way(name, [card, pin], "card reader");
        hold(card); hold(pin); kind("device", card); kind("secret", pin);
      }
    }
    if (answers.session) way(name, [use(answers.session)], "its app stays signed in");
    for (const o of t.recovery.filter(on)) {
      if (o === "email") way(name, [pick(o)], "reset link by e-mail", true);
      if (o === "sms") way(name, [pick(o)], "code by SMS", true);
      if (o === "codes") {
        const codes = `codes_${name}`;
        way(name, [codes], "backup codes on paper", true);
        hold(codes); kind("credential", codes);
      }
      if (o === "questions") {
        const answersThing = `answers_${name}`;
        way(name, [answersThing], "security questions", true);
        hold(answersThing); kind("secret", answersThing);
      }
      if (o === "id") {
        way(name, ["id"], "identity document", true);
        if (!info.vertices.has("id")) { hold("id"); kind("device", "id"); }
      }
    }
    if (!thing(name).ways.length) errors.push("Choose at least one way in.");
    if (answers.keptIn && pwd && !answers.samePassword) way(pwd, [answers.keptIn], `kept in ${answers.keptIn}`);
    later.forEach((f) => f());
    if (t.transfers && answers.transfers) {
      const transfer = `${name}_transfer`;
      kind("account", transfer);
      thing(transfer).description = "transfers";
      way(transfer, [name, use(answers.transfers)], "the login and a confirmation");
    }
  }
  const list = [...things.values()];
  const fresh = list.filter((x) => !info.vertices.has(x.name));
  return {
    things: list,
    init: fresh.filter((x) => x.held).map((x) => x.name),
    kinds: fresh.filter((x) => x.kind && x.kind !== "account").map((x) => [x.kind, x.name]),
    errors,
  };
}
