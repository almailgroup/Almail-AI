/**
 * Conversations: held in memory, saved to this browser's IndexedDB.
 * Replies stream into the store, so they carry on if you open another chat.
 */
import { createStore, delMany, entries, set as put } from "idb-keyval";
import { create } from "zustand";
import { streamReply } from "../api/chat";
import { titleFrom } from "../lib/chats";
import type { Attachment, Chat, Message, Tool } from "../lib/types";
import { useSettings } from "./settings";
import { showToast } from "./toast";

/** How often streamed text is drawn. Parsing Markdown for every word is wasteful. */
const DRAW_EVERY_MS = 50;

export interface Draft {
  text: string;
  files: Attachment[];
  tools: Tool[];
}

interface ChatsState {
  ready: boolean;
  chats: Record<string, Chat>;
  activeId: string | null;
}

export const useChats = create<ChatsState>(() => ({ ready: false, chats: {}, activeId: null }));

const db = createStore("almail", "chats");
const running = new Map<string, AbortController>();

const getChat = (id: string): Chat | undefined => useChats.getState().chats[id];

export async function loadChats() {
  try {
    const saved = await entries<string, Chat>(db);
    useChats.setState({ chats: Object.fromEntries(saved.map(([id, chat]) => [id, settle(chat)])) });
  } catch {
    showToast("Chats can't be saved in this browser window.");
  }
  openChat(chatInAddress());
  useChats.setState({ ready: true });
}

export function chatInAddress() {
  return /^#\/chat\/(.+)$/.exec(location.hash)?.[1] ?? null;
}

export function openChat(id: string | null) {
  useChats.setState({ activeId: id && getChat(id) ? id : null });
}

export function sendMessage(draft: Draft) {
  const { activeId } = useChats.getState();
  const id = activeId ?? crypto.randomUUID();
  if (running.has(id)) return;
  const chat = getChat(id) ?? {
    id,
    title: titleFrom(draft.text, draft.files[0]?.name),
    pinned: false,
    updatedAt: 0,
    messages: [],
  };
  const message: Message = {
    id: crypto.randomUUID(),
    role: "user",
    at: Date.now(),
    text: draft.text.trim(),
    files: draft.files,
    tools: draft.tools,
  };
  write({ ...chat, messages: [...chat.messages, message] });
  useChats.setState({ activeId: id });
  void reply(id);
}

/** Replaces a message the user sent, and answers again from there. */
export function editMessage(chatId: string, messageId: string, text: string) {
  const chat = getChat(chatId);
  const index = chat?.messages.findIndex((message) => message.id === messageId) ?? -1;
  if (!chat || index < 0 || running.has(chatId)) return;
  write({ ...chat, messages: [...chat.messages.slice(0, index), { ...chat.messages[index]!, text: text.trim() }] });
  void reply(chatId);
}

/** Drops a reply, with anything after it, and asks for a new one. */
export function retryReply(chatId: string, messageId: string) {
  const chat = getChat(chatId);
  const index = chat?.messages.findIndex((message) => message.id === messageId) ?? -1;
  if (!chat || index < 1 || running.has(chatId)) return;
  write({ ...chat, messages: chat.messages.slice(0, index) });
  void reply(chatId);
}

export function stopReply(chatId: string) {
  running.get(chatId)?.abort();
}

export function updateChat(id: string, patch: Partial<Pick<Chat, "title" | "pinned">>) {
  const chat = getChat(id);
  if (!chat) return;
  write({ ...chat, ...patch });
  void save(id);
}

export function deleteChat(id: string) {
  const chat = getChat(id);
  if (!chat) return;
  forget([id]);
  showToast("Chat deleted", {
    label: "Undo",
    run: () => {
      write(settle(chat));
      void save(id);
    },
  });
}

export function deleteAllChats() {
  forget(Object.keys(useChats.getState().chats));
}

function forget(ids: string[]) {
  ids.forEach(stopReply);
  useChats.setState(({ chats, activeId }) => ({
    chats: Object.fromEntries(Object.entries(chats).filter(([id]) => !ids.includes(id))),
    activeId: activeId && ids.includes(activeId) ? null : activeId,
  }));
  delMany(ids, db).catch(() => {});
}

async function reply(chatId: string) {
  const chat = getChat(chatId)!;
  const tools = chat.messages.at(-1)?.tools ?? [];
  const controller = new AbortController();
  running.set(chatId, controller);

  const message: Message = { id: crypto.randomUUID(), role: "assistant", at: Date.now(), text: "", tools, status: "streaming" };
  write({ ...chat, updatedAt: Date.now(), messages: [...chat.messages, message] });
  void save(chatId);

  let text = "";
  let drawn = 0;
  let end: Partial<Message> = { status: undefined };
  try {
    const pieces = streamReply({
      messages: chat.messages.map(({ role, text, files }) => ({ role, text, files })),
      instructions: useSettings.getState().instructions.trim(),
      tools,
      signal: controller.signal,
    });
    for await (const piece of pieces) {
      if (controller.signal.aborted) break;
      text += piece;
      if (Date.now() - drawn >= DRAW_EVERY_MS) {
        drawn = Date.now();
        patchMessage(chatId, message.id, { text });
      }
    }
    if (controller.signal.aborted) end = { status: "stopped" };
    else if (!text.trim()) throw new Error("No reply came back.");
  } catch (error) {
    end = controller.signal.aborted
      ? { status: "stopped" }
      : { status: "error", error: error instanceof Error ? error.message : "Something went wrong." };
  }
  // Undo can bring a chat back, and restart it, before this one has wound down.
  if (running.get(chatId) === controller) running.delete(chatId);
  patchMessage(chatId, message.id, { text, ...end });
  void save(chatId);
}

function patchMessage(chatId: string, messageId: string, patch: Partial<Message>) {
  const chat = getChat(chatId);
  if (!chat) return;
  write({ ...chat, messages: chat.messages.map((message) => (message.id === messageId ? { ...message, ...patch } : message)) });
}

function write(chat: Chat) {
  useChats.setState(({ chats }) => ({ chats: { ...chats, [chat.id]: chat } }));
}

async function save(id: string) {
  const chat = getChat(id);
  if (!chat) return;
  try {
    await put(id, chat, db);
  } catch {
    showToast("This chat couldn't be saved. Your browser storage may be full.");
  }
}

/** A reply cut off by a reload or a delete can't resume, so mark it stopped. */
function settle(chat: Chat): Chat {
  return {
    ...chat,
    messages: chat.messages.map((message) => (message.status === "streaming" ? { ...message, status: "stopped" } : message)),
  };
}
