/** Small, pure helpers for lists of conversations. */
import { allText, text } from "../i18n";
import { currentLanguage } from "../store/settings";
import { currentPath } from "./tree";
import type { Chat } from "./types";

const TITLE_LENGTH = 48;

export function titleFrom(message: string, fileName?: string) {
  // "Explain in simple terms: gravity" is better called "gravity".
  const starter = allText.flatMap((language) => language.starters).find(({ text }) => message.startsWith(text.trimEnd()));
  const subject = (starter && message.slice(starter.text.trimEnd().length).trim()) || message.trim();
  const lines = subject.split("\n").map((line) => line.trim());
  // "Hi", then the question on the next line.
  const line = lines.find((line) => line.replace(OPENING, "")) ?? lines[0]!;
  const rest = line.replace(OPENING, "").replace(/\s*[?؟]+$/, "");
  // One word on its own says less than the whole question.
  return shorten(/\S\s+\S/.test(rest) ? capitalise(rest) : line) || fileName || text().newChat;
}

/** Leaves names like iPhone alone. */
const capitalise = (words: string) => (/^\p{Ll}\p{Lu}/u.test(words) ? words : words[0]!.toUpperCase() + words.slice(1));

/**
 * Many questions start with the same words. In a narrow list, "What is the
 * difference between…" says nothing about which chat it is.
 */
const OPENING =
  /^(?:(?:(?:hi|hello|hey|مرحبا|السلام عليكم(?: ورحمة الله(?: وبركاته)?)?)\s*(?:[,،!.:]+|$)|(?:please|(?:can|could|would) you|how (?:do|can|should) i|i (?:want|need)(?: you)? to|(?:what(?:['’]s| is) )?the difference between|من فضلك|لو سمحت|هل يمكنك|أريد أن|كيف يمكنني|(?:ما (?:هو |هي )?)?الفرق بين)(?=[\s,،!.:]))[\s,،!.:]*)+/i;

function shorten(line: string) {
  if (line.length <= TITLE_LENGTH) return line;
  // Spread out, because cutting by position can split an emoji.
  const cut = [...line].slice(0, TITLE_LENGTH).join("");
  const space = cut.lastIndexOf(" ");
  return `${cut.slice(0, space > 20 ? space : undefined).trimEnd()}…`;
}

const locale = () => `${currentLanguage()}-u-nu-latn`;

/** "25 seconds", or "1 minute 5 seconds". */
export function duration(seconds: number) {
  const unit = (value: number, unit: string) => new Intl.NumberFormat(locale(), { style: "unit", unit, unitDisplay: "long" }).format(value);
  const minutes = Math.floor(seconds / 60);
  return [minutes ? unit(minutes, "minute") : "", seconds % 60 || !minutes ? unit(seconds % 60, "second") : ""].filter(Boolean).join(currentLanguage() === "ar" ? " و" : " ");
}

export const timeOfDay = (time: number) => new Date(time).toLocaleTimeString(locale(), { hour: "numeric", minute: "2-digit" });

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
