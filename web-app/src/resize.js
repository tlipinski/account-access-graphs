// The handles between the panels: one sets how the width is split between
// the cards and the drawing, the other how high both are. They set two CSS
// variables of <main>, which its grid in index.html uses. Like the theme,
// the sizes last until the page is closed.

const MIN_WIDTH = 300, MIN_HEIGHT = 240; // px; MIN_WIDTH also in index.html
const KEY_STEP = 24;

const clamp = (x, low, high) => Math.max(low, Math.min(high, x));

/** Makes an element a handle. `axis`: "x" or "y", the way it moves;
 * `range()`: the lowest, current and highest size in px; `set(px)`, or
 * `set(null)` for the default; `panels()`: how many panels of that size are
 * one after another before the handle. */
function handle(node, { axis, range, set, panels = () => 1 }) {
  const describe = () => {
    const [min, now, max] = range().map(Math.round);
    Object.assign(node, { ariaValueMin: min, ariaValueNow: now, ariaValueMax: max });
  };
  const resize = (px) => {
    const [min, , max] = range();
    set(px === null ? null : clamp(px, min, max));
    describe();
  };
  // in the page, not the window: it may scroll meanwhile
  const at = (e) => (axis === "x" ? e.pageX : e.pageY);

  node.addEventListener("pointerdown", (e) => {
    if (e.button !== 0) return;
    node.setPointerCapture(e.pointerId);
    const from = at(e), size = range()[1];
    const move = (m) => resize(size + (at(m) - from) / panels());
    node.toggleAttribute("data-dragging", true);
    node.addEventListener("pointermove", move);
    node.addEventListener("lostpointercapture", () => {
      node.toggleAttribute("data-dragging", false);
      node.removeEventListener("pointermove", move);
    }, { once: true });
  });
  node.addEventListener("dblclick", () => resize(null));
  node.addEventListener("keydown", (e) => {
    const [less, more] = axis === "x" ? ["ArrowLeft", "ArrowRight"] : ["ArrowUp", "ArrowDown"];
    if (e.key !== less && e.key !== more) return;
    e.preventDefault(); // no scrolling
    resize(range()[1] + (e.key === more ? KEY_STEP : -KEY_STEP));
  });
  addEventListener("resize", describe);
  describe();
}

export function createHandles({ main, cards, drawing, width, height }) {
  const setVariable = (name, value) => (value === null ? main.style.removeProperty(name) : main.style.setProperty(name, value));
  handle(width, {
    axis: "x",
    range: () => {
      const both = cards.offsetWidth + drawing.offsetWidth;
      return [MIN_WIDTH, cards.offsetWidth, Math.max(MIN_WIDTH, both - MIN_WIDTH)];
    },
    // a part of the width, so that it follows the size of the window
    set: (px) => setVariable("--cards", px === null ? null
      : `${(100 * (px + width.offsetWidth / 2)) / (cards.offsetWidth + width.offsetWidth + drawing.offsetWidth)}%`),
  });
  handle(height, {
    axis: "y",
    range: () => [MIN_HEIGHT, cards.offsetHeight, Math.max(MIN_HEIGHT, 1.5 * innerHeight)],
    set: (px) => setVariable("--panels", px === null ? null : `${px}px`),
    // in a narrow window the cards are above the drawing
    panels: () => (drawing.offsetTop > cards.offsetTop ? 2 : 1),
  });
}
