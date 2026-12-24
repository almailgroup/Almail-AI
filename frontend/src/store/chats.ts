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
import { carryOn, cutBack, join, maybeRepeating, withoutEndMark } from "../lib/resume";
import { addMessage, canContinue, currentPath, isUnfinished, mergeChats, pathBefore, showMessage, upgradeChat, versionsOf } from "../lib/tree";
import type { Attachment, Chat, Message, Progress } from "../lib/types";
import { type Draft, EMPTY_DRAFT, NEW_CHAT, readDraft, writeDraft } from "./drafts";
import { forgetReply, keepReply, keptReplies, keptReply } from "./partials";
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
  /** What the AI is doing in chats where the next words haven't arrived, and since when. */
  progress: Record<string, { state: Progress; since: number }>;
}

export const useChats = create<ChatsState>(() => ({
  ready: false,
  chats: {},
  activeId: null,
  temporary: false,
  found: null,
  progress: {},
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
    useChats.setState({ chats: Object.fromEntries(all.map(([id, chat]) => [id, settle(upgradeChat(chat), "away")])) });
    await Promise.all(Object.values(useChats.getState().chats).map(recoverAll));
    await Promise.all(keptReplies().map(([id, chatId]) => recover(chatId, id)));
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
function reply(chatId: string, answerTo?: string) {
  const chat = getChat(chatId)!;
  const asked = chat.messages.find((message) => message.id === answerTo) ?? currentPath(chat).at(-1)!;
  const message: Message = {
    id: crypto.randomUUID(),
    parentId: asked.id,
    role: "assistant",
    at: Date.now(),
    text: "",
    tools: asked.tools ?? [],
    status: "streaming",
  };
  write({ ...addMessage(chat, message), updatedAt: Date.now() });
  const controller = new AbortController();
  running.set(chatId, controller);
  return navigator.locks.request(lockOf(message.id), () => receive(chatId, message.id, controller));
}

/** Carries on a reply that was cut short, in the same message. */
export function continueReply(chatId: string, messageId: string) {
  // If the lock is taken, another tab is already carrying it on.
  return navigator.locks.request(lockOf(messageId), { ifAvailable: true }, async (lock) => {
    if (!lock) return;
    await catchUp(chatId);
    const chat = getChat(chatId);
    const message = chat?.messages.find((other) => other.id === messageId);
    if (!chat || !message || isBusy(chat) || !canContinue(message)) return;
    const controller = new AbortController();
    running.set(chatId, controller);
    patchMessage(chatId, messageId, { status: "streaming", error: undefined, retryAt: undefined, continued: (message.continued ?? 0) + 1 });
    await receive(chatId, messageId, controller, message);
  });
}

/** Fills in a reply as it arrives. `before` is what it was, if it's being carried on. */
async function receive(chatId: string, messageId: string, controller: AbortController, before?: Message) {
  void save(chatId);
  const chat = getChat(chatId);
  const asked = chat ? pathBefore(chat, messageId) : [];
  const { tools, continued } = chat?.messages.find((message) => message.id === messageId) ?? {};
  const cut = before && cutBack(before.text);
  const messages: Message[] = asked.filter((message) => message.text || message.files?.length);
  if (cut) {
    messages.push({ ...before, text: cut.text }, { id: "", parentId: null, role: "user", at: 0, text: carryOn(cut) });
  }

  const keep = (text: string, end?: Pick<Message, "status" | "error">) => {
    if (!chat?.temporary && getChat(chatId)) keepReply(messageId, { chatId, text, continued, end });
  };

  let words = "";
  let text = before?.text ?? "";
  let timer: ReturnType<typeof setTimeout> | undefined;
  const draw = () => {
    timer = undefined;
    patchMessage(chatId, messageId, { text });
  };
  let end: Pick<Message, "status" | "error" | "retryAt"> = {};
  setProgress(chatId, "waiting");
  try {
    if (!chat) return;
    const events = streamReply({
      messages,
      instructions: useSettings.getState().instructions.trim(),
      tools: tools ?? [],
      signal: controller.signal,
    });
    for await (const event of events) {
      if (controller.signal.aborted) break;
      if ("progress" in event) {
        setProgress(chatId, event.progress);
        continue;
      }
      setProgress(chatId, null);
      words += event.text;
      // The old words stay up until it's clear the new ones aren't just repeating them.
      if (cut && maybeRepeating(cut, words)) continue;
      text = cut ? join(cut, words) : words;
      keep(text);
      timer ??= setTimeout(draw, DRAW_EVERY_MS);
    }
    if (controller.signal.aborted) end = { status: "stopped" };
    else if (!words.trim()) throw new ReplyError("busy");
  } catch (error) {
    if (controller.signal.aborted) end = { status: "stopped" };
    else if (error instanceof ReplyError) end = { status: "error", error: error.problem, retryAt: error.retryAt };
    else {
      console.error(error);
      end = { status: "error", error: "failed" };
    }
  } finally {
    clearTimeout(timer);
    setProgress(chatId, null);
    // Undo can bring a chat back, and restart it, before this one has wound down.
    if (running.get(chatId) === controller) running.delete(chatId);
  }
  if (cut) {
    const more = withoutEndMark(words);
    // A finished reply may well end in words it has used before, so only the same ending counts as a repeat.
    const old = end.status ? cut.text.includes(more.trim()) : cut.text.endsWith(more.trim());
    if (!old) text = join(cut, more);
    // Stopped before anything new arrived, so it's still only the first part.
    else if (end.status === "stopped") end = { status: before.status, error: before.error };
  }
  keep(text, end);
  patchMessage(chatId, messageId, { text, status: end.status, error: end.error, retryAt: end.retryAt });
  if (!getChat(chatId) || (await save(chatId))) forgetReply(messageId);
}

function setProgress(chatId: string, state: Progress | null) {
  const { [chatId]: now, ...others } = useChats.getState().progress;
  if (now?.state === state || (!now && !state)) return;
  useChats.setState({ progress: state ? { ...others, [chatId]: { state, since: now?.since ?? Date.now() } } : others });
}

/* Picking up after a page that closed --------------------------------------- */

/** Held for as long as a reply is being written, so other tabs can tell when its page has gone. */
const lockOf = (messageId: string) => `almail:reply:${messageId}`;
const awaited = new Set<string>();

/** Settles a reply if nothing is writing it any more. If something is, waits for that to end. */
async function recover(chatId: string, messageId: string) {
  const settled = await navigator.locks.request(lockOf(messageId), { ifAvailable: true }, async (lock) => {
    if (lock) await settleReply(chatId, messageId);
    return Boolean(lock);
  });
  if (settled || awaited.has(messageId)) return;
  awaited.add(messageId);
  void navigator.locks.request(lockOf(messageId), () => {
    awaited.delete(messageId);
    return settleReply(chatId, messageId);
  });
}

const recoverAll = (chat: Chat) =>
  Promise.all(chat.messages.filter((message) => message.status === "away").map((message) => recover(chat.id, message.id)));

/** Only called while holding the reply's lock. */
async function settleReply(chatId: string, messageId: string) {
  const stored = await catchUp(chatId);
  const message = stored?.messages.find((other) => other.id === messageId);
  const kept = keptReply(messageId);
  // Usually it finished normally, or its chat was deleted.
  if (!message || !isUnfinished(message)) return forgetReply(messageId);
  const newer = kept && (kept.continued ?? 0) >= (message.continued ?? 0);
  patchMessage(chatId, messageId, {
    text: newer ? kept.text : message.text,
    status: newer && kept.end ? kept.end.status : "interrupted",
    error: newer ? kept.end?.error : undefined,
  });
  if (await save(chatId)) forgetReply(messageId);
}

/** Takes in whatever other tabs have saved. */
async function catchUp(chatId: string) {
  const stored = await read<Chat>(chatId, db).catch(() => undefined);
  if (!stored) return;
  const theirs = settle(upgradeChat(stored), "away");
  const mine = getChat(chatId);
  if (mine) write(mergeChats(theirs, mine));
  return theirs;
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
  // A reply being written in another tab has its words in the kept copy, which goes with the chat.
  const messages = chat.messages.map((message) =>
    message.status === "away" ? { ...message, text: keptReply(message.id)?.text ?? message.text } : message,
  );
  forget([id]);
  showToast(strings().chatDeleted, {
    label: strings().undo,
    run: () => {
      write(settle({ ...chat, messages }, "interrupted"));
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

/** Returns false if it couldn't be saved. */
async function save(id: string) {
  const chat = getChat(id);
  if (!chat || chat.temporary) return true;
  try {
    const stored = await saveCombined(chat);
    if (!stored) {
      drop([id]);
      return true;
    }
    saved.add(id);
    // Pick up anything another tab had added.
    const mine = getChat(id);
    if (mine && stored.messages.length > mine.messages.length) write(mergeChats(settle(stored, "away"), mine));
    otherTabs.postMessage({ saved: id } satisfies News);
    return true;
  } catch {
    showToast(strings().cantSave);
    return false;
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
  const chat = mine ? { ...mergeChats(incoming, mine), title: theirs.title, pinned: theirs.pinned } : incoming;
  write(chat);
  void recoverAll(chat);
};

/** No reply in a stored copy is being written by this tab. */
function settle(chat: Chat, status: "interrupted" | "away"): Chat {
  return { ...chat, messages: chat.messages.map((message) => (isUnfinished(message) ? { ...message, status } : message)) };
}
