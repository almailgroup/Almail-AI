/**
 * Models write math as \( … \) and \[ … \], but the Markdown parser only knows
 * dollar signs. This converts one to the other and leaves code untouched.
 * Single dollars stay as they are, so "$5 or $10" is still a price.
 */
export function normalizeMath(markdown: string) {
  return markdown
    .split(/(```[\s\S]*?(?:```|$)|`[^`\n]*`)/)
    .map((part, index) =>
      index % 2
        ? part
        : part
            .replace(/\\\[([\s\S]+?)\\\]/g, (_, math: string) => `\n$$$$\n${math.trim()}\n$$$$\n`)
            .replace(/\\\(([\s\S]+?)\\\)/g, (_, math: string) => `$$$$${math.trim()}$$$$`),
    )
    .join("");
}
