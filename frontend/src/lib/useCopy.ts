import { useState } from "react";
import { text } from "../i18n";
import { showToast } from "../store/toast";

/** Copies text, with a formatted version if there is one, and says so for a moment. */
export function useCopy() {
  const [copied, setCopied] = useState(false);
  const copy = async (plain: string, html?: string) => {
    try {
      if (html && "ClipboardItem" in window) {
        const as = (type: string, content: string) => ({ [type]: new Blob([content], { type }) });
        await navigator.clipboard.write([new ClipboardItem({ ...as("text/plain", plain), ...as("text/html", html) })]);
      } else {
        await navigator.clipboard.writeText(plain);
      }
      setCopied(true);
      setTimeout(() => setCopied(false), 1500);
    } catch {
      showToast(text().cantCopy);
    }
  };
  return [copied, copy] as const;
}
