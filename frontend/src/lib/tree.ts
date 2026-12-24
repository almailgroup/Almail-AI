/**
 * A chat is a tree. Editing a message or trying a reply again adds a new
 * version beside the old one, so nothing is ever thrown away. What's on screen
 * is one path through the tree.
 */
import { TOOLS } from "./tools";
import type { Chat, Message } from "./types";

const START = "start";

/** The versions of a message, itself included, oldest first. */
export function versionsOf(chat: Chat, message: Message) {
  const all = chat.messages.filter((other) => other.parentId === message.parentId && other.role === message.role);
  // A failed try with nothing in it isn't worth going back to.
  return all.filter((other) => other === message || other.text || other.files?.length || other.status !== "error");
}

export function currentPath(chat: Chat): Message[] {
  const children = new Map<string, Message[]>();
  for (const message of chat.messages) {
    const key = message.parentId ?? START;
    children.set(key, [...(children.get(key) ?? []), message]);
  }
  const path: Message[] = [];
  let key = START;
  for (;;) {
    const options = children.get(key);
    if (!options) return path;
    const next = options.find((message) => message.id === chat.picked[key]) ?? options.at(-1)!;
    path.push(next);
    children.delete(key); // Guards against a damaged chat that loops.
    key = next.id;
  }
}

/** Adds a message and shows it. */
export function addMessage(chat: Chat, message: Message): Chat {
  return {
    ...chat,
    messages: [...chat.messages, message],
    picked: { ...chat.picked, [message.parentId ?? START]: message.id },
  };
}

/** Shows the path that leads to a message. */
export function showMessage(chat: Chat, id: string): Chat {
  const byId = new Map(chat.messages.map((message) => [message.id, message]));
  const picked = { ...chat.picked };
  const seen = new Set<string>();
  for (let at = byId.get(id); at && !seen.has(at.id); at = at.parentId ? byId.get(at.parentId) : undefined) {
    seen.add(at.id);
    picked[at.parentId ?? START] = at.id;
  }
  return { ...chat, picked };
}

/** Combines two copies of a chat, from two tabs or from a backup. Keeps every message. */
export function mergeChats(theirs: Chat, mine: Chat): Chat {
  const messages = new Map(theirs.messages.map((message) => [message.id, message]));
  for (const message of mine.messages) {
    const other = messages.get(message.id);
    messages.set(message.id, other ? better(other, message) : message);
  }
  return {
    ...mine,
    updatedAt: Math.max(theirs.updatedAt, mine.updatedAt),
    messages: [...messages.values()].sort((a, b) => a.at - b.at),
    picked: { ...theirs.picked, ...mine.picked },
  };
}

function better(theirs: Message, mine: Message) {
  const unfinished = (message: Message) => message.status === "streaming" || message.status === "away";
  if (mine.status === "streaming" || unfinished(theirs)) return mine;
  if (unfinished(mine)) return theirs;
  return theirs.text.length > mine.text.length ? theirs : mine;
}

/** Chats saved before versions existed are a plain list. This links them up. */
export function upgradeChat(chat: Chat): Chat {
  if (chat.picked && chat.messages.every((message) => message.parentId !== undefined)) return chat;
  return {
    ...chat,
    picked: chat.picked ?? {},
    messages: chat.messages.map((message, index) => ({
      ...message,
      parentId: chat.messages[index - 1]?.id ?? null,
      // Some early tools were removed.
      tools: message.tools?.filter((tool) => TOOLS.includes(tool)),
    })),
  };
}
