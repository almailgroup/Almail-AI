/**
 * Turns a reply on screen into something that pastes well: real tables and
 * headings for Word, Outlook and Excel, and clean text for everything else.
 */

const CELL = "border:1px solid #bbb;padding:4px 8px;text-align:start;vertical-align:top";

export function toHtml(reply: Element) {
  const copy = reply.cloneNode(true) as Element;
  copy.querySelectorAll(".code-head, annotation").forEach((node) => node.remove());
  copy.querySelectorAll("table").forEach((node) => node.setAttribute("style", "border-collapse:collapse"));
  copy.querySelectorAll("th, td").forEach((node) => node.setAttribute("style", CELL));
  copy.querySelectorAll("pre, code").forEach((node) => node.setAttribute("style", "font-family:Consolas,monospace;white-space:pre-wrap"));
  copy.querySelectorAll("*").forEach((node) => ["class", "tabindex", "dir"].forEach((name) => node.removeAttribute(name)));
  return `<div dir="${getComputedStyle(reply).direction}">${copy.innerHTML}</div>`;
}

export const toPlain = (reply: Element) => blocks(reply).join("\n\n");

const BLOCKS = new Set(["P", "DIV", "UL", "OL", "PRE", "TABLE", "BLOCKQUOTE", "H1", "H2", "H3", "H4", "H5", "H6", "HR", "SECTION"]);

function blocks(parent: Element): string[] {
  const found: string[] = [];
  let line = "";
  const endLine = () => {
    if (line.trim()) found.push(line.trim());
    line = "";
  };
  for (const node of parent.childNodes) {
    if (node instanceof Element && BLOCKS.has(node.tagName)) {
      endLine();
      found.push(...block(node));
    } else {
      line += inline(node);
    }
  }
  endLine();
  return found;
}

function block(node: Element): string[] {
  if (node.classList.contains("code-head") || node.tagName === "HR") return [];
  if (node.tagName === "PRE") return [node.textContent!.replace(/\n$/, "")];
  if (node.tagName === "TABLE") {
    const rows = [...(node as HTMLTableElement).rows];
    return [rows.map((row) => [...row.cells].map((cell) => inline(cell).trim()).join("\t")).join("\n")];
  }
  if (node.tagName === "UL" || node.tagName === "OL") {
    const first = node.tagName === "OL" ? (node as HTMLOListElement).start : 0;
    const items = [...node.children].map((item, index) => {
      const mark = first ? `${first + index}. ` : "• ";
      return mark + blocks(item).join("\n").replaceAll("\n", "\n   ");
    });
    return [items.join("\n")];
  }
  return blocks(node);
}

function inline(node: Node): string {
  if (!(node instanceof Element)) return node.textContent ?? "";
  // A line break is always followed by a new line in the text.
  if (node.tagName === "BR") return "";
  // Math is copied the way it was written.
  const math = node.querySelector("annotation");
  if (math && node.matches("math, .katex, .katex-display")) return math.textContent ?? "";
  if (node.tagName === "INPUT") return (node as HTMLInputElement).checked ? "[x]" : "[ ]";
  return [...node.childNodes].map(inline).join("");
}
