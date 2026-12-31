/** The drawing's DOT source, laid out from top to bottom instead of from left
 * to right. */
export const topToBottom = (dot) => dot.replace("\n  rankdir=LR;\n", "\n  rankdir=TB;\n");
