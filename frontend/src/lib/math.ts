/**
 * Models write math as \( … \), \[ … \], $$ … $$ or $ … $. The Markdown parser is
 * set to know only double dollars, so this turns every kind into those and leaves
 * code and prices alone.
 */
export function normalizeMath(markdown: string) {
  let out = "";
  let end = 0;
  const add = (text: string) => (out += (out.endsWith("$") && text.startsWith("$") ? " " : "") + text);

  PIECE.lastIndex = 0;
  for (let match; (match = PIECE.exec(markdown)); ) {
    const [whole] = match;
    const { block, inline, double, single, space } = match.groups!;
    if (whole[0] !== "$" && !block && !inline) continue; // Code or an escaped character.
    add(markdown.slice(end, match.index));
    end = PIECE.lastIndex;

    const line = out.slice(out.lastIndexOf("\n") + 1);
    const [lead] = LEAD.exec(line)!;
    const row = line[lead.length] === "|";
    const after = /^[ \t]*(.?)/.exec(markdown.slice(end, end + 99))![1];
    const alone = line === lead && !after;
    const body = (block ?? inline ?? double ?? single ?? "").trim();

    const math: unknown = block
      ? !/^(?=.*\p{L}{3})[\p{L}\p{M}\s,.'-]+$/u.test(body) && (alone || !/^\d+$/.test(body)) // Not "\[Your name\]" or "\[1\]".
      : inline ||
        (double && alone) ||
        (body &&
          !(space && !/[\\^_]/.test(body)) && // "5 $ - 10 $"
          !(single && /[A-Za-z\p{Nd}]$/u.test(line)) && // "US$5", "5$"
          looksLikeMath(body, markdown.charAt(end), row));

    if (!math) {
      // Try again just past the opening mark, which may have been a price.
      const mark = block ? "\\[" : /^\$+/.exec(whole)![0];
      add(mark.length > 1 ? mark.replaceAll("$", "\\$") : mark);
      PIECE.lastIndex = end = match.index + mark.length;
    } else if (!row && (block || (double && (alone || double.includes("\n"))))) {
      // A block has to repeat the indent and ">" of the list or quote it is in.
      const listed = /^[ \t>]*([-*+]|\d+[.)])[ \t]/m.test(out);
      const indent = listed || lead.includes(">") ? lead.replace(/[^\s>]/g, " ") : "";
      const lines = body.split("\n").map((text) => (indent.includes(">") ? text.replace(/^[ \t>]+/, "") : text).trim());
      add([line === lead ? "$$" : `\n${indent}$$`, ...lines.filter(Boolean), "$$"].join(`\n${indent}`));
      if (after) {
        add(`\n${indent}`);
        while (/[ \t]/.test(markdown.charAt(end))) PIECE.lastIndex = ++end;
      }
    } else {
      // A bare % would start a TeX comment, and a bare | would end the table cell.
      const text = body.replace(/\s+/g, " ").replace(/\\.|[%|]/g, (mark) => (mark === "%" ? "\\%" : mark === "|" && row ? "\\vert " : mark));
      add(`$$ ${text} $$`);
    }
  }
  return add(markdown.slice(end));
}

/** Tells "$x = 5$" from two prices in one sentence, such as "$5 or 10$". */
function looksLikeMath(text: string, next: string, row: boolean) {
  if (/\\[A-Za-z]/.test(text)) return true;
  if (/\n|\*\*|[^\P{L}\p{Script=Latin}\p{Script=Greek}]/u.test(text)) return false;
  if (/.[-+*/=<&|:;,.([{]$/.test(text) && /^[A-Za-z]?$/.test(next)) return false; // "$a/$b", or as much of it as has arrived
  if (!/^[-+.]?\p{Nd}/u.test(text)) return !/[a-z]{2,}\s+[a-z]{2,}/.test(text);
  return !(/[a-z]{4,}|[\w.,;:!?)]\s+(?!d[a-z]\b)[A-Za-z][a-z]+/.test(text) || (row && text.includes("|")));
}

/** Whatever opens a line inside a list or a quote. */
const LEAD = /^(?:[ \t]*(?:>|(?:[-*+]|\d+[.)])(?=[ \t])))*[ \t]*/;

const PIECE = new RegExp(
  [
    // Code: a fence, open or closed, then a span. A last line that may still become a span counts too.
    /^[ \t>]*(?:(?:[-*+]|\d+[.)])[ \t]+)*(?<fence>`{3,}(?!.*`)|~{3,}).*(?:\n(?![ \t>]*\k<fence>[`~]*[ \t]*$).*)*(?:\n.*)?/,
    /(?<ticks>`+)(?!`)(?:(?:(?!\n\s*\n)[^])*?[^`]\k<ticks>(?!`)|.*(?![^]))?/,
    /\\\[(?<block>(?:\\[^[\]]|[^\\])+?)\\\]/,
    /\\\((?<inline>(?:\\[^()]|(?!\n\s*\n)[^\\])+?)\\\)/,
    /\\[^]/,
    /\$\$(?!\$)(?<double>(?:\\[^]|[^\\$]|\$(?!\$))+?)\$\$(?!\$)/,
    // As in Pandoc: no space just inside the dollars (or one on both sides), no digit after them.
    /\$(?!\$)(?<space> ?)(?<single>(?:\\[^()[\]\n]|[^\\$`\s])(?:(?!\s*\n\s*\n)\s*(?:\\[^()[\]\n]|[^\\$`\s]))*)\k<space>\$(?![\p{Nd}$])/u,
    /\$\$+/,
  ]
    .map((part) => part.source)
    .join("|"),
  "gmu",
);
