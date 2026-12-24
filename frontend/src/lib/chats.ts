/** Small, pure helpers for lists of conversations. */
import { allText, text } from "../i18n";
import { currentPath } from "./tree";
import type { Chat } from "./types";

const TITLE_LENGTH = 48;

export function titleFrom(message: string, fileName?: string) {
  // "Explain in simple terms: gravity" is better called "gravity".
  const starter = allText.flatMap((language) => language.starters).find(({ text }) => message.startsWith(text.trimEnd()));
  const subject = (starter && message.slice(starter.text.trimEnd().length).trim()) || message.trim();
  const line = subject.split("\n")[0]!.trim() || fileName || text().newChat;
  if (line.length <= TITLE_LENGTH) return line;
  const cut = line.slice(0, TITLE_LENGTH);
  return `${cut.slice(0, cut.lastIndexOf(" ") > 20 ? cut.lastIndexOf(" ") : TITLE_LENGTH)}…`;
}

export interface Match {
  messageId?: string;
  /** The words around the match. */
  snippet?: string;
}

/** Looks in messages first, because that's where a result can jump to. */
export function findIn(chat: Chat, query: string): Match | null {
  const needle = query.trim().toLowerCase();
  for (const message of chat.messages) {
    const at = message.text.toLowerCase().indexOf(needle);
    if (at < 0) continue;
    const from = Math.max(0, at - 24);
    const snippet = message.text.slice(from, at + needle.length + 60).replace(/[*`#|]/g, "").replace(/\s+/g, " ").trim();
    return { messageId: message.id, snippet: (from ? "…" : "") + snippet };
  }
  return chat.title.toLowerCase().includes(needle) ? {} : null;
}

export type GroupName = "pinned" | "today" | "yesterday" | "week" | "older";

/** Newest first, split into the headings the sidebar shows. */
export function groupChats(chats: Chat[], now = new Date()) {
  const daysAgo = (days: number) => new Date(now.getFullYear(), now.getMonth(), now.getDate() - days).getTime();
  const group = (name: GroupName, has: (chat: Chat) => boolean) => ({ name, has, chats: [] as Chat[] });
  const groups = [
    group("pinned", (chat) => chat.pinned),
    group("today", (chat) => chat.updatedAt >= daysAgo(0)),
    group("yesterday", (chat) => chat.updatedAt >= daysAgo(1)),
    group("week", (chat) => chat.updatedAt >= daysAgo(7)),
    group("older", () => true),
  ];
  for (const chat of [...chats].sort((a, b) => b.updatedAt - a.updatedAt)) {
    groups.find(({ has }) => has(chat))!.chats.push(chat);
  }
  return groups.filter((group) => group.chats.length);
}

export function toMarkdown(chat: Chat) {
  const turns = currentPath(chat).map((message) => {
    const files = message.files?.length ? `\n\n_${message.files.map((file) => file.name).join(", ")}_` : "";
    return `**${message.role === "user" ? text().you : "Almail AI"}**\n\n${message.text}${files}`;
  });
  return `# ${chat.title}\n\n${turns.join("\n\n---\n\n")}\n`;
}
