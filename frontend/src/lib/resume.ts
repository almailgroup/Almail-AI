/** Carrying on a reply that was cut short, so that it reads as one piece. */

export interface Cut {
  /** What is kept, up to a clean edge. */
  text: string;
  /** The spacing that was cut off with the rest. */
  gap: string;
  /** For languages written without spaces: add nothing between the two halves. */
  tight?: boolean;
}

/**
 * Goes back to the last whole word, or the last whole line of code or of a table.
 * Null if there's too little to carry on from, so it's better answered afresh.
 */
export function cutBack(reply: string): Cut | null {
  const whole = reply.trimEnd();
  const lastLine = whole.slice(whole.lastIndexOf("\n") + 1);
  const start = whole.length - lastLine.length;
  if (start && (openFence(whole) !== null || /^\s*\|/.test(lastLine))) return { text: whole.slice(0, start).trimEnd(), gap: "\n" };
  // Between paragraphs, or just after a code block, what comes next starts on its own line.
  const lines = /\s*$/.exec(reply)![0].replace(/[^\n]/g, "") || (/^\s*(`{3,}|~{3,})$/.test(lastLine) ? "\n\n" : "");
  if (lines) return { text: whole, gap: lines };
  // The end of a sentence is already a clean edge, but "3." may be half of 3.14, and a mark after a space opens something.
  if (/[.!?…؟۔。！？:;؛)\]}"'”»*_`]$/.test(whole) && !/\d\.$|(?:^|\s)["'“«*_`]+$/.test(whole)) return { text: whole, gap: "" };
  const word = /(\s+)(\S{1,40})$/.exec(whole);
  if (!word) return whole.length > 40 ? { text: whole, gap: "", tight: true } : null;
  const text = whole.slice(0, word.index);
  // A list or heading sign left on its own goes too.
  const mark = /(^|\n+)[ \t]*(?:[-*+>]|#{1,6}|\d+[.)])$/.exec(text);
  return mark?.index ? { text: text.slice(0, mark.index), gap: mark[1]! } : { text, gap: word[1]! };
}

/** The language of the code block a text stops inside, or null. */
function openFence(text: string) {
  let open: { mark: string; language: string } | null = null;
  for (const [, mark, after] of text.matchAll(/^[ \t]*(`{3,}|~{3,})([^\n`]*)$/gm)) {
    const language = after!.trim();
    if (!open) open = { mark: mark!, language };
    else if (mark![0] === open.mark[0] && mark!.length >= open.mark.length && !language) open = null;
  }
  return open && open.language;
}

/** True while the new words might only be the old ones said again. */
export const maybeRepeating = (cut: Cut, more: string) => more.trim().length < 24 || cut.text.includes(more.trim());

/** Puts the two halves together, leaving out whatever was said twice. */
export function join({ text, gap, tight }: Cut, more: string) {
  if (openFence(text) !== null) more = more.replace(/^\s*(?:`{3,}|~{3,})[^\s`]+[ \t]*\n/, "");
  const said = more.trimStart();
  for (let size = Math.min(text.length, said.length); size >= 16; size--) {
    if (text.endsWith(said.slice(0, size))) return text + said.slice(size);
  }
  if (!said) return text;
  if (gap.includes("\n")) return text + gap + more.replace(/^(?:[ \t]*\n)+/, "");
  if (tight || /^\s*\n/.test(more)) return text + more;
  if (!gap && /^(?:[-*+>] |#{1,6} |\d+[.)] |\||`{3}|~{3})/.test(said)) {
    const inList = /(?:^|\n)[ \t]*(?:[-*+>]|\d+[.)]|\|)[^\n]*$/.test(text);
    return text + (inList ? "\n" : "\n\n") + more;
  }
  return text + (gap || (/^[,.;:!?،؛؟)\]]/.test(said) ? "" : " ")) + said;
}

const NOTHING_LEFT = "∎";

/** What the model is asked. Never shown or saved. */
export const carryOn = ({ text }: Cut) =>
  `Your last reply was cut off by a connection problem. It ended with: "${text.slice(-80)}"\n\n` +
  "Carry on from exactly there. Write only what comes next, in the same language and formatting as that reply. " +
  "Don't repeat anything, apologise or comment, and don't reopen a code block that is already open. " +
  `If the reply was already complete, answer only ${NOTHING_LEFT}`;

export const withoutEndMark = (more: string) => (more.trim() === NOTHING_LEFT ? "" : more);
