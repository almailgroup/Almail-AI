export type Role = "user" | "assistant";
export type Tool = "think";
/** What the AI is doing before it writes. */
export type Progress = "waiting" | "thinking" | "calculating" | "searching";

/** What went wrong with a reply. The words for each are in src/i18n. */
export type ReplyProblem =
  | "offline" | "limit" | "daily" | "quota" | "busy" | "slow" | "blocked" | "too_large" | "setup" | "cut" | "failed";

export interface Attachment {
  id: string;
  name: string;
  type: string;
  size: number;
  kind: "image" | "pdf" | "text";
  /** A data URL for images and PDFs. For text and Office files, their text. */
  data: string;
}

export interface Message {
  id: string;
  /** The message this one follows, or null at the start of a chat. */
  parentId: string | null;
  role: Role;
  text: string;
  at: number;
  files?: Attachment[];
  tools?: Tool[];
  /**
   * Assistant messages only. Missing means finished. "away" means another tab
   * is writing this reply, and "interrupted" that its page closed first.
   */
  status?: "streaming" | "away" | "interrupted" | "stopped" | "error";
  error?: ReplyProblem;
  /** When a limit that refused this message ends. */
  retryAt?: number;
  /** How many times a reply that was cut short has been carried on. */
  continued?: number;
}

export interface Chat {
  id: string;
  title: string;
  pinned: boolean;
  updatedAt: number;
  /** Every version of every message. See lib/tree.ts. */
  messages: Message[];
  /** Which version is showing: the parent's id (or "start") to the chosen message's id. */
  picked: Record<string, string>;
  /** Never saved, and gone once you leave it. */
  temporary?: boolean;
}
