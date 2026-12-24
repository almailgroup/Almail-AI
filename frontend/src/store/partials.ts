/**
 * Replies that are still being written, kept safe a few times a second. A chat
 * can hold 8 MB of files, so saving all of it that often would be far too slow.
 * Only the words go here, in localStorage, which still saves while a page closes.
 */
import type { Message } from "../lib/types";

export interface Kept {
  chatId: string;
  text: string;
  continued?: number;
  /** How it ended, if it did but the chat hasn't been saved since. */
  end?: Pick<Message, "status" | "error">;
}

const PREFIX = "almail:reply:";
const SAVE_EVERY_MS = 200;
const waiting = new Map<string, Kept>();
let timer: ReturnType<typeof setTimeout> | undefined;
let last = 0;

export function keepReply(id: string, kept: Kept) {
  waiting.set(id, kept);
  // Checked here too, because browsers slow the timers of hidden tabs.
  if (kept.end || Date.now() - last >= SAVE_EVERY_MS) flush();
  else timer ??= setTimeout(flush, SAVE_EVERY_MS);
}

function flush() {
  clearTimeout(timer);
  timer = undefined;
  last = Date.now();
  for (const [id, kept] of waiting) {
    try {
      localStorage.setItem(PREFIX + id, JSON.stringify(kept));
    } catch {
      // Storage is full or blocked. An earlier copy, if there is one, stays.
    }
  }
  waiting.clear();
}

export function keptReply(id: string): Kept | null {
  try {
    return JSON.parse(localStorage.getItem(PREFIX + id) ?? "null");
  } catch {
    return null;
  }
}

export function forgetReply(id: string) {
  waiting.delete(id);
  try {
    localStorage.removeItem(PREFIX + id);
  } catch {
    // Storage is blocked, so nothing was kept.
  }
}

/** The ids of every reply being kept, with the chat each is in. */
export function keptReplies(): [id: string, chatId: string][] {
  try {
    return Object.keys(localStorage)
      .filter((name) => name.startsWith(PREFIX))
      .map((name) => name.slice(PREFIX.length))
      .map((id) => [id, keptReply(id)?.chatId ?? ""]);
  } catch {
    return [];
  }
}

window.addEventListener("pagehide", flush);
document.addEventListener("visibilitychange", () => document.hidden && flush());
