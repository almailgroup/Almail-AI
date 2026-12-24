/** Scrolls to a search match and marks it. Returns a function that clears the mark. */
export function highlight(row: Element, query: string) {
  const needle = query.trim().toLowerCase();
  const ranges: Range[] = [];
  const walker = document.createTreeWalker(row, NodeFilter.SHOW_TEXT);
  while (walker.nextNode()) {
    const node = walker.currentNode as Text;
    const words = node.data.toLowerCase();
    // Lower-casing changes the length of a few letters, which would shift the mark.
    if (words.length !== node.data.length) continue;
    for (let at = words.indexOf(needle); at >= 0; at = words.indexOf(needle, at + needle.length)) {
      const range = new Range();
      range.setStart(node, at);
      range.setEnd(node, at + needle.length);
      ranges.push(range);
    }
  }
  (ranges[0]?.startContainer.parentElement ?? row).scrollIntoView({ block: "center" });
  if (!("highlights" in CSS)) return () => {};
  CSS.highlights.set("found", new Highlight(...ranges));
  return () => void CSS.highlights.delete("found");
}
