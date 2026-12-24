/** Saving every chat to a file, and reading it back. */
import { TOOLS } from "./tools";
import { upgradeChat } from "./tree";
import type { Attachment, Chat, Message, ReplyProblem } from "./types";

const FORMAT = "almail-ai-backup";

export const toBackup = (chats: Chat[]) =>
  JSON.stringify({ format: FORMAT, version: 1, chats: chats.filter((chat) => !chat.temporary) });

/** Checks every field, since the file could have come from anywhere. Throws if it isn't a backup. */
export function fromBackup(json: string): Chat[] {
  const backup = JSON.parse(json);
  if (backup?.format !== FORMAT || !Array.isArray(backup.chats)) throw new Error("Not a backup");
  return backup.chats.map(readChat);
}

function readChat(chat: any): Chat {
  if (!chat?.id || !Array.isArray(chat.messages)) throw new Error("Not a chat");
  return upgradeChat({
    id: String(chat.id),
    title: String(chat.title),
    pinned: chat.pinned === true,
    updatedAt: Number(chat.updatedAt) || 0,
    messages: chat.messages.map(readMessage),
    picked: Object.fromEntries(Object.entries(chat.picked ?? {}).map(([key, value]) => [key, String(value)])),
  });
}

function readMessage(message: any): Message {
  const status =
    message.status === "error" || message.status === "stopped" ? message.status
    : ["streaming", "away", "interrupted"].includes(message.status) ? "interrupted"
    : undefined;
  return {
    id: String(message.id),
    parentId: message.parentId == null ? null : String(message.parentId),
    role: message.role === "assistant" ? "assistant" : "user",
    text: String(message.text ?? ""),
    at: Number(message.at) || 0,
    files: Array.isArray(message.files) ? message.files.filter(isSafe) : [],
    tools: TOOLS.filter((tool) => Array.isArray(message.tools) && message.tools.includes(tool)),
    ...(status ? { status } : {}),
    ...(status === "error" ? { error: String(message.error) as ReplyProblem } : {}),
    ...(message.continued > 0 ? { continued: Number(message.continued) } : {}),
  };
}

function isSafe(file: any): file is Attachment {
  const starts = { image: "data:image/", pdf: "data:application/pdf", text: "" }[String(file?.kind)];
  return starts !== undefined && typeof file.data === "string" && file.data.startsWith(starts) && typeof file.name === "string";
}
