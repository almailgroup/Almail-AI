/**
 * Reads the text out of Word, Excel and PowerPoint files, in the browser.
 * They are zip files of XML, so this unpacks the parts that hold words.
 */
import { strFromU8, unzipSync } from "fflate";
import { text } from "../i18n";

/** Stops a small file that unpacks into an enormous one. */
const MAX_UNPACKED = 80 * 1024 * 1024;

type Parts = Record<string, Uint8Array>;

export function officeText(bytes: Uint8Array): string {
  let unpacked = 0;
  let pictures = false;
  const parts = unzipSync(bytes, {
    filter: ({ name, originalSize }) => {
      pictures ||= /\/(media|charts)\/[^/]+$/.test(name);
      if (!/\.(xml|rels)$/.test(name)) return false;
      unpacked += originalSize;
      if (unpacked > MAX_UNPACKED) throw new Error("Too big");
      return true;
    },
  });
  const reader = parts["word/document.xml"] ? wordText : parts["xl/workbook.xml"] ? excelText : parts["ppt/presentation.xml"] ? powerPointText : null;
  if (!reader) throw new Error("Not an Office file");
  const words = reader(parts);
  // Said in the text, so the AI knows it too.
  return words.trim() && pictures ? `${words}\n\n${text().files.leftOut}` : words;
}

function read(parts: Parts, path: string) {
  const part = parts[path];
  if (!part) return null;
  const page = new DOMParser().parseFromString(strFromU8(part), "application/xml");
  if (page.querySelector("parsererror")) throw new Error("Damaged");
  return page;
}

/** Elements by name, whatever prefix the file gives them. */
const all = (node: Document | Element, name: string) => [...node.getElementsByTagNameNS("*", name)];
const childrenOf = (node: Element, name: string) => [...node.children].filter((child) => child.localName === name);

/** The files a part links to, by link id. */
function links(parts: Parts, path: string) {
  const at = path.lastIndexOf("/");
  const folder = path.slice(0, at);
  const page = read(parts, `${folder}/_rels/${path.slice(at + 1)}.rels`);
  return new Map(
    (page ? all(page, "Relationship") : []).map((link) => {
      const target = new URL(link.getAttribute("Target") ?? "", `file:///${folder}/`).pathname.slice(1);
      return [link.getAttribute("Id"), target] as const;
    }),
  );
}

const linkId = (node: Element) => [...node.attributes].find((item) => item.localName === "id" && item.prefix)?.value ?? null;

/* Word --------------------------------------------------------------------- */

function wordText(parts: Parts) {
  const body = all(read(parts, "word/document.xml")!, "body")[0]!;
  return wordBlocks(body).join("\n\n");
}

function wordBlocks(parent: Element): string[] {
  return [...parent.children].flatMap((node) => {
    if (node.localName === "p") {
      const words = wordParagraph(node);
      return words.trim() ? [words] : [];
    }
    if (node.localName === "tbl") {
      const rows = childrenOf(node, "tr").map((row) =>
        childrenOf(row, "tc").map((cell) => wordBlocks(cell).join(" ").replace(/\s+/g, " ")).join("\t"),
      );
      return [rows.join("\n")];
    }
    // Wrappers, such as content controls, hold more of the same.
    return ["sdt", "sdtContent", "customXml", "ins"].includes(node.localName) ? wordBlocks(node) : [];
  });
}

function wordParagraph(paragraph: Element) {
  let words = "";
  const walk = (node: Element) => {
    for (const child of node.children) {
      if (child.localName === "t") words += child.textContent;
      else if (child.localName === "tab") words += "\t";
      else if (child.localName === "br" || child.localName === "cr") words += "\n";
      // Deleted text, and the older duplicate that some shapes carry.
      else if (!["del", "moveFrom", "Fallback", "pPr", "rPr"].includes(child.localName)) walk(child);
    }
  };
  walk(paragraph);
  return words;
}

/* Excel -------------------------------------------------------------------- */

function excelText(parts: Parts) {
  const book = read(parts, "xl/workbook.xml")!;
  const files = links(parts, "xl/workbook.xml");
  const from1904 = /^(1|true)$/.test(all(book, "workbookPr")[0]?.getAttribute("date1904") ?? "");
  const shared = read(parts, "xl/sharedStrings.xml");
  const strings = shared ? all(shared, "si").map(richText) : [];
  const dates = dateStyles(parts);

  return all(book, "sheet")
    .flatMap((sheet) => {
      const page = read(parts, files.get(linkId(sheet)) ?? "");
      const rows = page ? all(page, "row").map((row) => excelRow(row, strings, dates, from1904)) : [];
      const filled = rows.filter((row) => row.trim());
      return filled.length ? [`${text().sheet}: ${sheet.getAttribute("name")}\n${filled.join("\n")}`] : [];
    })
    .join("\n\n");
}

/** Text, without the pronunciation hints some languages add. */
const richText = (node: Element) =>
  all(node, "t").filter((part) => part.parentElement?.localName !== "rPh").map((part) => part.textContent).join("");

function excelRow(row: Element, strings: string[], dates: Set<number>, from1904: boolean) {
  const cells: string[] = [];
  for (const cell of childrenOf(row, "c")) {
    // Empty cells are left out of the file, so the address says where this goes.
    const column = columnNumber(cell.getAttribute("r"));
    while (cells.length < column) cells.push("");
    const value = childrenOf(cell, "v")[0]?.textContent ?? "";
    const type = cell.getAttribute("t");
    let words = value;
    if (type === "s") words = strings[Number(value)] ?? "";
    else if (type === "inlineStr") words = richText(cell);
    else if (type === "b") words = value === "1" ? "TRUE" : "FALSE";
    else if (!type || type === "n") {
      if (value && dates.has(Number(cell.getAttribute("s") ?? 0))) words = excelDate(Number(value), from1904);
      // Excel stores 0.3 as 0.30000000000000004, and shows 15 digits.
      else if (value) words = String(Number(Number(value).toPrecision(15)));
    }
    cells.push(words.replace(/\s+/g, " "));
  }
  return cells.join("\t").trimEnd();
}

function columnNumber(address: string | null) {
  const letters = /^[A-Z]+/.exec(address ?? "")?.[0] ?? "";
  return [...letters].reduce((sum, letter) => sum * 26 + letter.charCodeAt(0) - 64, 0) - 1;
}

/** Dates are stored as plain numbers. Only the cell's style says otherwise. */
function dateStyles(parts: Parts) {
  const page = read(parts, "xl/styles.xml");
  const found = new Set<number>();
  if (!page) return found;
  const custom = new Map(all(page, "numFmt").map((item) => [item.getAttribute("numFmtId"), item.getAttribute("formatCode") ?? ""]));
  const formats = all(page, "cellXfs")[0];
  (formats ? childrenOf(formats, "xf") : []).forEach((style, index) => {
    const id = style.getAttribute("numFmtId");
    const code = custom.get(id);
    const builtIn = (Number(id) >= 14 && Number(id) <= 22) || (Number(id) >= 45 && Number(id) <= 47);
    // Colours and literal words in a format aren't date letters.
    if (code === undefined ? builtIn : /[ymdhs]/i.test(code.replace(/"[^"]*"|\[[^\]]*\]|\\./g, ""))) found.add(index);
  });
  return found;
}

function excelDate(days: number, from1904: boolean) {
  const date = new Date(Math.round(((days + (from1904 ? 1462 : 0) - 25569) * 86_400_000) / 1000) * 1000);
  if (Number.isNaN(date.getTime())) return String(days);
  const [day, time] = date.toISOString().slice(0, 19).split("T") as [string, string];
  if (days < 1) return time;
  return time === "00:00:00" ? day : `${day} ${time}`;
}

/* PowerPoint --------------------------------------------------------------- */

function powerPointText(parts: Parts) {
  const files = links(parts, "ppt/presentation.xml");
  return all(read(parts, "ppt/presentation.xml")!, "sldId")
    .flatMap((slide, index) => {
      const path = files.get(linkId(slide)) ?? "";
      const page = read(parts, path);
      if (!page) return [];
      const notesPath = [...links(parts, path).values()].find((file) => file.includes("notesSlides/"));
      const notes = notesPath && read(parts, notesPath);
      const words = slideText(page);
      const notesWords = notes ? slideText(notes) : "";
      if (!words && !notesWords) return [];
      return [`${text().slide} ${index + 1}\n${words}${notesWords ? `\n${text().notes}: ${notesWords}` : ""}`];
    })
    .join("\n\n");
}

function slideText(page: Document) {
  const rows = new Set<Element>();
  const lines: string[] = [];
  for (const paragraph of all(page, "p")) {
    // A table row becomes one line.
    const row = paragraph.closest("*|tr");
    if (row && rows.has(row)) continue;
    if (row) rows.add(row);
    const line = row ? childrenOf(row, "tc").map(slideWords).join("\t") : slideWords(paragraph);
    if (line.trim()) lines.push(line);
  }
  return lines.join("\n");
}

/** Leaves out fields, which are slide numbers and dates. */
const slideWords = (node: Element) =>
  all(node, "t").filter((part) => part.parentElement?.localName !== "fld").map((part) => part.textContent).join("");
