import { useState } from "react";
import { showToast } from "../store/toast";

/** Copies text, and says so for a moment. */
export function useCopy() {
  const [copied, setCopied] = useState(false);
  const copy = async (text: string) => {
    try {
      await navigator.clipboard.writeText(text);
      setCopied(true);
      setTimeout(() => setCopied(false), 1500);
    } catch {
      showToast("Your browser blocked copying. Select the text and copy it instead.");
    }
  };
  return [copied, copy] as const;
}
