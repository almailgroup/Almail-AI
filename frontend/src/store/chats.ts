/**
 * Conversations: held in memory, saved to this browser's IndexedDB, and kept
 * in step between tabs. Replies stream into the store, so they carry on if you
 * open another chat.
 */
import { createStore, delMany, entries, get as read } from "idb-keyval";
import { create } from "zustand";
import { ReplyError, streamReply } from "../api/chat";
import { text as strings } from "../i18n";
import { titleFrom } from "../lib/chats";
import { addMessage, currentPath, mergeChats, showMessage, upgradeChat, versionsOf } from "../lib/tree";
import type { Attachment, Chat, Message } from "../lib/types";
import { type Draft, EMPTY_DRAFT, NEW_CHAT, readDraft, writeDraft } from "./drafts";
import { useSettings } from "./settings";
import { showToast } from "./toast";

/** How often streamed text is drawn. Parsing Markdown for every word is wasteful. */
const DRAW_EVERY_MS = 50;

interface ChatsState {
  ready: boolean;
  chats: Record<string, Chat>;
  activeId: string | null;
  /** The next new chat will be a temporary one. */
  temporary: boolean;
  /** A search result to scroll to. */
  found: { messageId: string; query: string } | null;
}

export const useChats = create<ChatsState>(() => ({
  ready: false,
  chats: {},
  activeId: null,
  temporary: false,
  found: null,
}));

const db = createStore("almail", "chats");
const running = new Map<string, AbortController>();
/** Chats known to be saved. If one is then missing, another tab deleted it. */
const saved = new Set<string>();

type News = { saved: string } | { deleted: string[] };
const otherTabs = new BroadcastChannel("almail");

const getChat = (id: string): Chat | undefined => useChats.getState().chats[id];
export const isBusy = (chat: Chat | undefined) => Boolean(chat?.messages.some((message) => message.status === "streaming"));

/* Opening ------------------------------------------------------------------ */

export async function loadChats() {
  try {
    const all = await entries<string, Chat>(db);
    for (const [id] of all) saved.add(id);
    useChats.setState({ chats: Object.fromEntries(all.map(([id, chat]) => [id, settle(upgradeChat(chat), "stopped")])) });
  } catch {
    showToast(strings().cantStore);
  }
  openChat(chatInAddress());
  useChats.setState({ ready: true });
}

export function chatInAddress() {
  return /^#\/chat\/(.+)$/.exec(location.hash)?.[1] ?? null;
}

export function openChat(id: string | null, found: ChatsState["found"] = null) {
  const { activeId } = useChats.getState();
  const next = id && getChat(id) ? id : null;
  if (activeId && activeId !== next && getChat(activeId)?.temporary) forget([activeId]);
  if (next && found) write(showMessage(getChat(next)!, found.messageId));
  useChats.setState({ activeId: next, found, temporary: false });
}

export function setTemporary(temporary: boolean) {
  useChats.setState({ temporary });
  // A copy counts as changed, so files are saved again if it's switched back off.
  const draft = readDraft(NEW_CHAT);
  writeDraft(NEW_CHAT, { ...draft, files: [...draft.files] }, !temporary);
}

/* Talking ------------------------------------------------------------------ */

export function sendMessage(draft: Draft) {
  const { activeId, temporary } = useChats.getState();
  const id = activeId ?? crypto.randomUUID();
  if (isBusy(getChat(id))) return;
  const chat: Chat = getChat(id) ?? {
    id,
    title: titleFrom(draft.text, draft.files[0]?.name),
    pinned: false,
    updatedAt: 0,
    messages: [],
    picked: {},
    ...(temporary ? { temporary } : {}),
  };
  const parentId = currentPath(chat).at(-1)?.id ?? null;
  write(addMessage(chat, userMessage(parentId, draft)));
  useChats.setState({ activeId: id, found: null });
  void reply(id);
}

/** Sends a changed copy of a message. The original stays as an earlier version. */
export function editMessage(chatId: string, messageId: string, text: string, files: Attachment[]) {
  const chat = getChat(chatId);
  const original = chat?.messages.find((message) => message.id === messageId);
  if (!chat || !original || isBusy(chat)) return;
  write(addMessage(chat, userMessage(original.parentId, { text, files, tools: original.tools ?? [] })));
  void reply(chatId);
}

/** Asks for another reply. The first one stays as an earlier version. */
export function retryReply(chatId: string, messageId: string) {
  const chat = getChat(chatId);
  const original = chat?.messages.find((message) => message.id === messageId);
  if (!chat || !original?.parentId || isBusy(chat)) return;
  write(showMessage(chat, original.parentId));
  void reply(chatId, original.parentId);
}

export function stopReply(chatId: string) {
  running.get(chatId)?.abort();
}

export function switchVersion(chatId: string, messageId: string, step: 1 | -1) {
  const chat = getChat(chatId);
  const message = chat?.messages.find((other) => other.id === messageId);
  if (!chat || !message) return;
  const versions = versionsOf(chat, message);
  const next = versions[versions.indexOf(message) + step];
  if (!next) return;
  write(showMessage(chat, next.id));
  void save(chatId);
}

function userMessage(parentId: string | null, { text, files, tools }: Draft): Message {
  return { id: crypto.randomUUID(), parentId, role: "user", at: Date.now(), text: text.trim(), files, tools };
}

/** Answers the last message showing, or the one given. */
async function reply(chatId: string, answerTo?: string) {
  const chat = getChat(chatId)!;
  let path = currentPath(chat);
  if (answerTo) path = path.slice(0, path.findIndex((message) => message.id === answerTo) + 1);
  const asked = path.at(-1)!;
  const tools = asked.tools ?? [];
  const controller = new AbortController();
  running.set(chatId, controller);

  const message: Message = {
    id: crypto.randomUUID(),
    parentId: asked.id,
    role: "assistant",
    at: Date.now(),
    text: "",
    tools,
    status: "streaming",
  };
  write({ ...addMessage(chat, message), updatedAt: Date.now() });
  void save(chatId);

  let text = "";
  let drawn = 0;
  let end: Partial<Message> = { status: undefined };
  try {
    const pieces = streamReply({
      messages: path.filter((other) => other.text || other.files?.length),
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
    else if (!text.trim()) throw new ReplyError("busy");
  } catch (error) {
    if (controller.signal.aborted) end = { status: "stopped" };
    else {
      if (!(error instanceof ReplyError)) console.error(error);
      end = { status: "error", error: error instanceof ReplyError ? error.problem : "failed" };
    }
  }
  // Undo can bring a chat back, and restart it, before this one has wound down.
  if (running.get(chatId) === controller) running.delete(chatId);
  patchMessage(chatId, message.id, { text, ...end });
  void save(chatId);
}

/* Organising --------------------------------------------------------------- */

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
  showToast(strings().chatDeleted, {
    label: strings().undo,
    run: () => {
      write(settle(chat, "stopped"));
      void save(id);
    },
  });
}

export function deleteAllChats() {
  forget(Object.keys(useChats.getState().chats));
}

/** Adds chats from a backup, combining any that are already here. */
export async function restoreChats(chats: Chat[]) {
  for (const chat of chats) {
    const mine = getChat(chat.id);
    write(mine ? mergeChats(chat, mine) : chat);
    await save(chat.id);
  }
}

/** Removes chats here, from storage and from other tabs. */
function forget(ids: string[]) {
  drop(ids);
  delMany(ids, db).catch(() => {});
  otherTabs.postMessage({ deleted: ids } satisfies News);
}

function drop(ids: string[]) {
  ids.forEach(stopReply);
  for (const id of ids) {
    saved.delete(id);
    writeDraft(id, EMPTY_DRAFT);
  }
  useChats.setState(({ chats, activeId }) => ({
    chats: Object.fromEntries(Object.entries(chats).filter(([id]) => !ids.includes(id))),
    activeId: activeId && ids.includes(activeId) ? null : activeId,
  }));
}

/* Saving ------------------------------------------------------------------- */

function write(chat: Chat) {
  useChats.setState(({ chats }) => ({ chats: { ...chats, [chat.id]: chat } }));
}

function patchMessage(chatId: string, messageId: string, patch: Partial<Message>) {
  const chat = getChat(chatId);
  if (!chat) return;
  write({ ...chat, messages: chat.messages.map((message) => (message.id === messageId ? { ...message, ...patch } : message)) });
}

async function save(id: string) {
  const chat = getChat(id);
  if (!chat || chat.temporary) return;
  try {
    const stored = await saveCombined(chat);
    if (!stored) return drop([id]);
    saved.add(id);
    // Pick up anything another tab had added.
    const mine = getChat(id);
    if (mine && stored.messages.length > mine.messages.length) write(mergeChats(settle(stored, "away"), mine));
    otherTabs.postMessage({ saved: id } satisfies News);
  } catch {
    showToast(strings().cantSave);
  }
}

/**
 * Reads the stored copy, combines the two and writes it back in one
 * transaction, so tabs can't overwrite each other. Returns null, and saves
 * nothing, if another tab has deleted the chat.
 */
function saveCombined(mine: Chat) {
  return db(
    "readwrite",
    (store) =>
      new Promise<Chat | null>((resolve, reject) => {
        let result: Chat | null = null;
        const request = store.get(mine.id);
        request.onsuccess = () => {
          const theirs = request.result as Chat | undefined;
          if (!theirs && saved.has(mine.id)) return;
          result = theirs ? mergeChats(upgradeChat(theirs), mine) : mine;
          store.put(result, mine.id);
        };
        store.transaction.oncomplete = () => resolve(result);
        store.transaction.onabort = store.transaction.onerror = () => reject(store.transaction.error);
      }),
  );
}

otherTabs.onmessage = async ({ data }: MessageEvent<News>) => {
  if ("deleted" in data) return drop(data.deleted);
  const theirs = await read<Chat>(data.saved, db).catch(() => undefined);
  if (!theirs) return;
  saved.add(theirs.id);
  const mine = getChat(theirs.id);
  const incoming = settle(theirs, "away");
  write(mine ? { ...mergeChats(incoming, mine), title: theirs.title, pinned: theirs.pinned } : incoming);
};

/** No reply in a stored copy is being written by this tab. */
function settle(chat: Chat, status: "stopped" | "away"): Chat {
  return {
    ...chat,
    messages: chat.messages.map((message) =>
      message.status === "streaming" || message.status === "away" ? { ...message, status } : message,
    ),
  };
}
