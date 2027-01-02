// The Tailwind classes of what the blocks and the forms are made of. Class
// names that are not Tailwind's (way, chip-name, add-way, …) have no style:
// scripts and tests find elements by them. Tailwind finds classes in the
// text of this file, so they are written out in full.

/** The colours of a thing, by its kind. */
export const KIND = {
  account: "border-ink bg-surface font-bold text-ink",
  plain: "border-plain-edge bg-surface text-ink",
  password: "border-password-edge bg-password-soft text-password",
  sms: "border-sms-edge bg-sms-soft text-sms",
  secret: "border-secret-edge bg-secret-soft text-secret",
  device: "border-device-edge bg-device-soft text-device",
  credential: "border-credential-edge bg-credential-soft text-credential",
};

const header = "flex flex-wrap items-center gap-1.5 rounded-t-[7px] -mx-2.5 -mt-2 mb-1.5 px-2.5 py-[5px]";
const about = "about w-full text-[13px] whitespace-pre-wrap";
const empty = "opacity-0 group-hover/way:opacity-70 focus-visible:opacity-70";

export const ui = {
  // text
  none: "text-muted",
  noneSmall: "text-[12px] text-muted",
  small: "text-[12px]",
  recovery: "text-bad",
  caution: "text-caution",
  recoveryLabel: "ml-1 inline-block rounded bg-bad-soft px-1.5 text-[12px] text-bad",
  backdoor: "mt-1.5 mb-0.5",
  backdoorLabel: "mr-1 inline-block rounded bg-head-attacker px-1.5 text-[12px] font-semibold text-on-head-attacker",
  problem: "text-[12px] text-bad",

  // the panel
  bar: "blocks-bar flex flex-wrap gap-1.5",
  legend: "text-[12px] text-muted",
  sample: "mr-1 mb-0.5 inline-block rounded-md border px-1.5 font-mono leading-[normal] whitespace-nowrap",
  banner: "text-[13px] text-bad",
  list: "blocks-list min-h-0 flex-1 overflow-auto pt-0.5 pr-1 pb-3 pl-0.5",

  // cards
  card: "acct mt-2 rounded-lg border border-line bg-surface px-2.5 py-2",
  added: "animate-added motion-reduce:animate-[added_1.2s_ease-in-out]",
  header: `${header} bg-head text-on-head`,
  headerDevice: `${header} bg-head-device text-on-head-device`,
  headerAttacker: `${header} bg-head-attacker text-on-head-attacker`,
  attackerName: "attacker-name border-0 bg-transparent py-0.5 pr-1 pl-0 font-bold text-inherit hover:underline",
  attackerGets: "opacity-85",
  attackerRemove: "way-x ml-auto border-0 bg-transparent px-1.5 py-0 text-inherit opacity-70 hover:opacity-100",
  attackerResult: "mt-1 text-[13px]",
  badge: "rounded-[10px] bg-page px-1.5 py-px text-[12px]",
  title: "ways-title mt-1.5 mb-0.5 text-[12px] text-muted",
  deviceButtons: "device-buttons mt-1.5 flex flex-wrap gap-x-1.5",

  // ways
  way: "way group/way flex flex-wrap items-center gap-1 py-0.5 data-off:[&>:not(.way-toggle):not(.way-x)]:opacity-45",
  and: "px-px text-[13px] font-semibold text-muted",
  add: "add border-dashed px-2 py-0 leading-[22px] text-muted",
  addWay: "add-way my-0.5 border-dashed px-2.5 py-0.5 text-[13px] text-muted",
  toggle: "way-toggle group/toggle ml-auto inline-flex min-w-[58px] items-center gap-[5px] border-0 bg-transparent px-1 py-0.5 text-[12px] text-muted group-data-off/way:font-semibold",
  knob: "h-3.5 w-6 rounded-[7px] bg-accent p-0.5 opacity-55 before:ml-2.5 before:block before:size-2.5 before:rounded-full before:bg-white before:content-[''] group-hover/toggle:opacity-100 group-data-off/way:bg-switch-off group-data-off/way:opacity-100 group-data-off/way:before:ml-0",
  removeWay: "way-x border-0 bg-transparent px-1.5 py-0 text-muted opacity-30 group-hover/way:opacity-100",

  // a block: a name, coloured by kind
  chip: "chip inline-flex items-stretch rounded-md border font-mono text-[13px] leading-[normal]",
  chipName: "chip-name border-0 bg-transparent px-2 py-0.5 text-inherit",
  chipRemove: "chip-x border-0 bg-transparent py-0 pr-1.5 pl-0.5 text-inherit opacity-45 hover:opacity-100",
  // the name in a card's header
  headChip: "chip inline-flex items-stretch font-mono text-[15px] leading-[normal] font-bold",
  headName: "chip-name border-0 bg-transparent py-0.5 pr-2 pl-0 text-inherit hover:underline",
  hand: "hand mr-1 inline size-[13px] align-[-2px]",

  // the card of a block, and the picker
  popover: "popover absolute z-20 flex max-h-[70vh] w-[min(380px,94vw)] flex-col gap-1.5 overflow-auto rounded-lg border border-line bg-surface px-3 py-2.5 text-[13px] shadow-[0_6px_24px_rgb(0_0_0/.25)]",
  picker: "popover picker absolute z-21 flex max-h-[70vh] w-[min(320px,94vw)] flex-col gap-1.5 overflow-auto rounded-lg border border-line bg-surface px-3 py-2.5 text-[13px] shadow-[0_6px_24px_rgb(0_0_0/.25)]",
  popTitle: "pop-title font-semibold",
  popInput: "min-w-0 flex-1 font-mono text-[13px] leading-[normal]",
  row: "flex items-center gap-1.5",
  heldRow: "held-label flex items-center gap-1.5 [&_.hand]:mr-0 [&_.hand]:text-muted",
  actions: "mt-1.5 flex items-center justify-between gap-1.5",
  danger: "border-bad text-[12px] text-bad",
  results: "pick-results flex flex-wrap gap-1",
  pickNew: "w-full text-[12px] text-muted",
  kinds: "kinds mt-[3px] flex flex-wrap gap-1",
  kind: "px-2 py-0.5 text-[12px] aria-pressed:outline-2 aria-pressed:outline-offset-1 aria-pressed:outline-current",

  // the Add form
  fields: "grid grid-cols-[auto_1fr] items-center gap-x-2.5 gap-y-1.5",
  fieldSelect: "justify-self-start",
  formInput: "w-[14em]",
  formRow: "my-[3px] flex flex-wrap items-center gap-x-2.5 gap-y-1",
  check: "my-[3px] mr-3.5 inline-flex items-center gap-1",
};

const editable = "editable cursor-text rounded border border-transparent bg-transparent px-1.5 py-px text-left hover:border-line";
const field = "editable rounded border border-accent bg-raised px-1.5 py-px text-ink";

/** Text that can be edited (blocks.js `editable`), by where it is: with a
 * value, without one (a card then shows none), and as a field. `graph` is
 * also for the cards that open from a name. */
export const EDITABLE = {
  graph: {
    shown: `${editable} ${about} mb-2 block text-muted italic`,
    empty: `${editable} ${about} mb-2 block text-muted opacity-70`,
    field: `${field} ${about} mb-2 block resize-y leading-[1.4]`,
  },
  card: {
    shown: `${editable} ${about} mb-1 -ml-1.5 block text-muted italic`,
    field: `${field} ${about} mb-1 block resize-y leading-[1.4]`,
  },
  note: {
    shown: `${editable} note ml-1 text-[12px] text-muted italic`,
    empty: `${editable} note ml-1 text-[12px] text-muted ${empty}`,
    field: `${field} note ml-1 min-w-[10em] flex-1 text-[12px]`,
  },
};
