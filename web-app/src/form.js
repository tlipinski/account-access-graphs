// The "Add" dialog: pick a template and answer its questions (templates.js
// builds what it adds).
import { el } from "./dom.js";
import { ui } from "./ui.js";
import { LOGIN, RECOVERY, TEMPLATES, UNLOCK, buildAddition, choices, defaultAnswers } from "./templates.js";

const dialog = document.getElementById("add-dialog");
const form = document.getElementById("add-form");
const problems = document.getElementById("add-errors");
const ok = document.getElementById("add-ok");

let info, answers, addition, onAdd;

/** Opens the dialog for a graph (graphInfo); `add(addition)` puts it
 * in. `stale`: the source has errors, so the lists are from an older version. */
export function openAddDialog(graph, add, stale = false) {
  info = graph;
  onAdd = add;
  document.getElementById("add-stale").hidden = !stale;
  render(answers?.template ?? "mail");
  dialog.showModal();
  form.querySelector("input[type=text]").select();
}

ok.onclick = () => {
  if (addition.errors.length) return;
  dialog.close();
  onAdd(addition);
};
document.getElementById("add-cancel").onclick = () => dialog.close();

function refresh() {
  addition = buildAddition(answers, info);
  const notes = [];
  if (addition.init.length) notes.push(`You hold: ${addition.init.join(", ")}.`);
  const kinds = addition.kinds.filter(([, v]) => !info.kinds.has(v));
  if (kinds.length) notes.push("Kinds: " + kinds.map(([k, v]) => `${v} (${k})`).join(", ") + ".");
  document.getElementById("add-notes").textContent = notes.join(" ");
  problems.replaceChildren(...addition.errors.map((e) => el("li", {}, e)));
  ok.disabled = addition.errors.length > 0;
}

function render(template) {
  answers = defaultAnswers(template, info);
  const what = el("select", { id: "add-what", className: ui.fieldSelect },
    ...Object.entries(TEMPLATES).map(([id, t]) => el("option", { value: id, selected: id === template }, t.label)));
  what.onchange = () => { render(what.value); form.querySelector("#add-what").focus(); };
  const name = el("input", { type: "text", id: "add-name", className: ui.formInput, value: answers.name, spellcheck: false, autocomplete: "off" });
  name.oninput = () => { answers.name = name.value; refresh(); };
  name.onkeydown = (e) => { if (e.key === "Enter") ok.click(); };
  form.replaceChildren(
    el("div", { className: ui.fields },
      el("label", { htmlFor: "add-what" }, "What"), what,
      el("label", { htmlFor: "add-name" }, "Name"), name),
    ...(TEMPLATES[template].device ? deviceFields() : accountFields(TEMPLATES[template])));
  refresh();
}

function deviceFields() {
  const unlock = el("fieldset", {}, el("legend", {}, "Unlocks with"),
    ...Object.entries(UNLOCK).map(([id, u]) => check(u.label, answers.unlock.includes(id), (on) => {
      answers.unlock = on ? [...answers.unlock, id] : answers.unlock.filter((x) => x !== id);
    })));
  const sim = el("fieldset", {}, el("legend", {}, "Phone number"),
    check("Has the SIM card with your number", answers.sim, (on) => { answers.sim = on; }),
    check("The lock screen shows SMS previews", answers.preview, (on) => { answers.preview = on; }));
  return [unlock, sim];
}

function accountFields(t) {
  const c = choices(info);
  const word = t.password ?? "Password";
  const option = (id, spec) => {
    const a = answers.options[id];
    const label = spec.label.replace("Password", word);
    const box = check(label, a.on, (on) => { a.on = on; });
    if (!spec.pick) return box;
    const list = c[spec.pick];
    if (!list.length) {
      box.querySelector("input").disabled = true;
      return el("div", { className: ui.formRow }, box, el("span", { className: ui.none }, "(add an account first)"));
    }
    const select = pickList(list, a.pick, label, (v) => {
      a.pick = v;
      a.on = true;
      box.querySelector("input").checked = true;
    });
    return el("div", { className: ui.formRow }, box, select);
  };
  const more = [];
  const none = (text) => [{ value: "", label: text }];
  if (!t.password) {
    more.push(labelled("The password is kept in",
      pickList([...none("your head or on paper"), ...c.account], "", "The password is kept in", (v) => { answers.keptIn = v; })));
  }
  if (c.password.length) {
    more.push(labelled("It is the same password as",
      pickList([...none("none: its own password"), ...c.password], "", "It is the same password as", (v) => { answers.samePassword = v; })));
  }
  more.push(labelled("Its app stays signed in on",
    pickList([...none("no device"), ...c.device], "", "Its app stays signed in on", (v) => { answers.session = v; })));
  if (t.transfers) {
    const confirm = [
      ...none("nothing more"),
      ...c.number.map((o) => ({ ...o, label: `code by SMS to ${o.label}`, group: "SMS" })),
      ...c.device.map((o) => ({ ...o, label: `confirmation in the app on ${o.label}`, group: "App" })),
    ];
    more.push(labelled("Transfers also need", pickList(confirm, "", "Transfers also need", (v) => { answers.transfers = v; })));
  }
  return [
    el("fieldset", {}, el("legend", {}, "Ways in"), ...t.login.map((id) => option(id, LOGIN[id]))),
    el("fieldset", {}, el("legend", {}, "Recovery"), ...t.recovery.map((id) => option(id, RECOVERY[id]))),
    el("fieldset", {}, el("legend", {}, "More"), ...more),
  ];
}

function check(label, checked, set) {
  const input = el("input", { type: "checkbox", checked });
  input.onchange = () => { set(input.checked); refresh(); };
  return el("label", { className: ui.check }, input, " ", label);
}

function labelled(text, select) {
  return el("label", { className: ui.formRow }, el("span", {}, text), select);
}

/** A select; options with a `group` go into an optgroup of that name. */
function pickList(list, value, label, set) {
  const select = el("select", { ariaLabel: label });
  const groups = new Map();
  for (const o of list) {
    const option = el("option", { value: o.value, selected: o.value === value }, o.label);
    if (!o.group) { select.append(option); continue; }
    if (!groups.has(o.group)) select.append(groups.set(o.group, el("optgroup", { label: o.group })).get(o.group));
    groups.get(o.group).append(option);
  }
  select.onchange = () => { set(select.value); refresh(); };
  return select;
}
