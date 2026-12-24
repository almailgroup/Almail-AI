export type Role = "user" | "assistant";
export type Tool = "search" | "think" | "image";

export interface Attachment {
  id: string;
  name: string;
  type: string;
  size: number;
  kind: "image" | "pdf" | "text";
  /** A data URL for images and PDFs, the text itself for text files. */
  data: string;
}

export interface Message {
  id: string;
  role: Role;
  text: string;
  at: number;
  files?: Attachment[];
  tools?: Tool[];
  /** Assistant messages only. Missing means finished. */
  status?: "streaming" | "stopped" | "error";
  error?: string;
}

export interface Chat {
  id: string;
  title: string;
  pinned: boolean;
  updatedAt: number;
  messages: Message[];
}
