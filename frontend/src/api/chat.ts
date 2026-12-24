/**
 * The one place the front end meets the backend, which is backend/worker.js.
 *
 * On start the app asks the Worker whether it's ready. If the address answers
 * but isn't running our code yet, replies are samples and the page says so.
 * As soon as the Worker is installed, the same site gives real answers.
 */
import { create } from "zustand";
import type { Attachment, Message, Progress, ReplyProblem, Tool } from "../lib/types";
import { previewReply } from "./preview";

const WORKER = import.meta.env.VITE_WORKER_URL ?? "https://almail-ai.steep-band-c624.workers.dev/";

/** Attachments sent along with a message, counting earlier ones. The Worker takes 14 MB in all. */
const MAX_ATTACHED = 11_500_000;

export interface ChatRequest {
  /** The conversation so far, oldest first. The last one is the user's. */
  messages: Message[];
  instructions: string;
  tools: Tool[];
  signal: AbortSignal;
}

/** A failure the user can be told about. */
export class ReplyError extends Error {
  constructor(readonly problem: ReplyProblem, readonly retryAt?: number) {
    super(problem);
  }
}

// Assumed to be live until it answers, since it nearly always is.
export const useConnection = create<{ live: boolean }>(() => ({ live: true }));

/** Version 1 of the Worker refuses requests with the header that says which browser is asking. */
let version = 1;
const checked = checkWorker();

async function checkWorker() {
  let live: boolean;
  try {
    const response = await fetch(WORKER, { signal: AbortSignal.timeout(8000) });
    const answer = await response.json().catch(() => null);
    live = answer?.name === "almail-ai" && answer.ready === true;
    version = answer?.version ?? 1;
  } catch {
    // No answer at all means a connection problem, not a missing backend.
    live = true;
  }
  useConnection.setState({ live });
  return live;
}

/** A piece of Markdown, or what the AI is doing until the next one. */
export type ReplyEvent = { text: string } | { progress: Progress };

/** Throws a ReplyError if the reply can't be finished. */
export async function* streamReply(request: ChatRequest): AsyncGenerator<ReplyEvent> {
  // Stop works even while the first check is still waiting.
  const stopped = new Promise<never>((_, reject) => {
    request.signal.addEventListener("abort", () => reject(request.signal.reason), { once: true });
  });
  stopped.catch(() => {});
  if (await Promise.race([checked, stopped])) yield* workerReply(request);
  else for await (const text of previewReply(request)) yield { text };
}

async function* workerReply({ messages, instructions, tools, signal }: ChatRequest): AsyncGenerator<ReplyEvent> {
  let response: Response;
  try {
    response = await fetch(WORKER, {
      method: "POST",
      headers: { "Content-Type": "application/json", ...(version >= 2 ? { "X-Visitor": visitor() } : {}) },
      body: JSON.stringify({ messages: forWorker(messages), instructions, think: tools.includes("think") }),
      signal,
    });
  } catch {
    throw new ReplyError("offline");
  }
  if (!response.ok || !response.body) {
    const answer = await response.json().catch(() => null);
    throw new ReplyError(answer?.error ?? "failed", answer?.retryAfter ? Date.now() + answer.retryAfter * 1000 : undefined);
  }

  // One JSON event per line. The README lists them.
  const reader = response.body.pipeThrough(new TextDecoderStream()).getReader();
  let buffer = "";
  try {
    for (;;) {
      const { value, done } = await reader.read().catch(() => {
        throw new ReplyError("cut");
      });
      if (done) throw new ReplyError("cut");
      buffer += value;
      const lines = buffer.split("\n");
      buffer = lines.pop()!;
      for (const line of lines) {
        const event = JSON.parse(line);
        if (event.type === "text") yield { text: event.text };
        else if (event.type === "status") yield { progress: event.state };
        else if (event.type === "done") return;
        else if (event.type === "error") throw new ReplyError(event.code);
      }
    }
  } finally {
    void reader.cancel().catch(() => {});
  }
}

/** A random number for this browser, so that people who share a connection each get their own limit. */
function visitor() {
  const name = "almail:visitor";
  try {
    const id = localStorage.getItem(name) ?? crypto.randomUUID();
    localStorage.setItem(name, id);
    return id;
  } catch {
    return "";
  }
}

/** Keeps the newest attachments and only names older ones, so long chats don't resend everything. */
function forWorker(messages: Message[]) {
  let room = MAX_ATTACHED;
  return messages
    .toReversed()
    .map(({ role, text, files = [] }) => {
      const sent: Pick<Attachment, "name" | "kind" | "data">[] = [];
      const left: string[] = [];
      for (const { name, kind, data } of files) {
        room -= data.length;
        if (room >= 0) sent.push({ name, kind, data });
        else left.push(name);
      }
      const note = left.length ? `[Attached earlier, no longer available: ${left.join(", ")}]\n` : "";
      return { role, text: note + text, files: sent };
    })
    .reverse();
}
