/** The drawing's DOT source, laid out from bottom to top instead of from left
 * to right. */
export const bottomToTop = (dot) => dot.replace("\n  rankdir=LR;\n", "\n  rankdir=BT;\n");
