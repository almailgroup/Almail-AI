/**
 * The one place the front end meets the backend.
 *
 * The interface asks for a reply through `streamReply` and shows whatever
 * Markdown comes back, piece by piece. To connect a real backend, write a
 * function with the same `StreamReply` shape and export it here in place of
 * the preview, then set `isPreview` to false. Nothing else has to change.
 */
import type { Attachment, Role, Tool } from "../lib/types";
import { previewReply } from "./preview";

export interface ChatRequest {
  /** The conversation so far, oldest first. The last one is the user's. */
  messages: { role: Role; text: string; files?: Attachment[] }[];
  /** The user's own instructions from Settings. May be empty. */
  instructions: string;
  /** Tools the user switched on for this message. */
  tools: Tool[];
  /** Aborted when the user presses Stop. */
  signal: AbortSignal;
}

/**
 * Yields pieces of Markdown. Search sources go in as links and generated
 * images as `![alt](data:image/png;base64,…)`. Throw an Error with a readable
 * message to show it to the user with a Try again button.
 */
export type StreamReply = (request: ChatRequest) => AsyncIterable<string>;

export const streamReply: StreamReply = previewReply;

/** True while replies are samples rather than a real model's answers. */
export const isPreview = true;
