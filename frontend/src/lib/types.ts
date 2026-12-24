export type Role = "user" | "assistant";
export type Tool = "think";

/** What went wrong with a reply. The words for each are in src/i18n. */
export type ReplyProblem =
  | "offline" | "limit" | "quota" | "busy" | "blocked" | "too_large" | "setup" | "cut" | "failed";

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
   * is writing this reply.
   */
  status?: "streaming" | "away" | "stopped" | "error";
  error?: ReplyProblem;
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
