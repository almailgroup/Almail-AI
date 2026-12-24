/** Small, pure helpers for conversations. */
import type { Chat } from "./types";

const TITLE_LENGTH = 48;

export function titleFrom(text: string, fileName?: string) {
  const line = text.trim().split("\n")[0]?.trim() || fileName || "New chat";
  if (line.length <= TITLE_LENGTH) return line;
  const cut = line.slice(0, TITLE_LENGTH);
  return `${cut.slice(0, cut.lastIndexOf(" ") > 20 ? cut.lastIndexOf(" ") : TITLE_LENGTH)}…`;
}

export function matches(chat: Chat, query: string) {
  const needle = query.trim().toLowerCase();
  return (
    chat.title.toLowerCase().includes(needle) ||
    chat.messages.some((message) => message.text.toLowerCase().includes(needle))
  );
}

/** Newest first, split into the headings the sidebar shows. */
export function groupChats(chats: Chat[], now = new Date()) {
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const daysAgo = (days: number) => new Date(today.getFullYear(), today.getMonth(), today.getDate() - days).getTime();
  const groups = [
    { label: "Pinned", chats: [] as Chat[], has: (chat: Chat) => chat.pinned },
    { label: "Today", chats: [] as Chat[], has: (chat: Chat) => chat.updatedAt >= daysAgo(0) },
    { label: "Yesterday", chats: [] as Chat[], has: (chat: Chat) => chat.updatedAt >= daysAgo(1) },
    { label: "Last 7 days", chats: [] as Chat[], has: (chat: Chat) => chat.updatedAt >= daysAgo(7) },
    { label: "Older", chats: [] as Chat[], has: () => true },
  ];
  for (const chat of [...chats].sort((a, b) => b.updatedAt - a.updatedAt)) {
    groups.find((group) => group.has(chat))!.chats.push(chat);
  }
  return groups.filter((group) => group.chats.length);
}

export function toMarkdown(chat: Chat) {
  const turns = chat.messages.map((message) => {
    const files = message.files?.length ? `\n\n_Attached: ${message.files.map((file) => file.name).join(", ")}_` : "";
    return `**${message.role === "user" ? "You" : "Almail AI"}**\n\n${message.text}${files}`;
  });
  return `# ${chat.title}\n\n${turns.join("\n\n---\n\n")}\n`;
}
