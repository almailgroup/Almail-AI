/**
 * Unsent messages, one per chat, kept through a reload. Words go in
 * localStorage, which saves at once, even while the page is closing. Files are
 * too big for that, so they go in IndexedDB as they're added.
 */
import { createStore, del, entries, set as put } from "idb-keyval";
import type { Attachment, Tool } from "../lib/types";

export interface Draft {
  text: string;
  files: Attachment[];
  tools: Tool[];
}

export const EMPTY_DRAFT: Draft = { text: "", files: [], tools: [] };
/** The draft on the home screen, which has no chat yet. */
export const NEW_CHAT = "new";

const SAVE_AFTER_MS = 300;
const PREFIX = "almail:draft:";
const db = createStore("almail-drafts", "files");
const drafts = new Map<string, Draft>();
const unsaved = new Set<string>();
let timer: ReturnType<typeof setTimeout>;

export async function loadDrafts() {
  try {
    for (const name of Object.keys(localStorage)) {
      if (!name.startsWith(PREFIX)) continue;
      drafts.set(name.slice(PREFIX.length), { ...EMPTY_DRAFT, ...JSON.parse(localStorage.getItem(name)!) });
    }
    for (const [key, files] of await entries<string, Attachment[]>(db)) drafts.set(key, { ...readDraft(key), files });
  } catch {
    // Drafts still work until the page is closed.
  }
}

export const readDraft = (key: string) => drafts.get(key) ?? EMPTY_DRAFT;

/** `keep: false` holds the draft in memory only, for temporary chats. */
export function writeDraft(key: string, draft: Draft, keep = true) {
  const before = readDraft(key);
  drafts.set(key, draft);
  if (!keep) {
    unsaved.delete(key);
    localStorage.removeItem(PREFIX + key);
    del(key, db).catch(() => {});
    return;
  }
  if (draft.files !== before.files) (draft.files.length ? put(key, draft.files, db) : del(key, db)).catch(() => {});
  unsaved.add(key);
  clearTimeout(timer);
  timer = setTimeout(saveWords, SAVE_AFTER_MS);
}

function saveWords() {
  for (const key of unsaved) {
    const { text, tools } = readDraft(key);
    try {
      if (text || tools.length) localStorage.setItem(PREFIX + key, JSON.stringify({ text, tools }));
      else localStorage.removeItem(PREFIX + key);
    } catch {
      // Storage is full or blocked.
    }
  }
  unsaved.clear();
}

window.addEventListener("pagehide", saveWords);
document.addEventListener("visibilitychange", () => document.hidden && saveWords());
