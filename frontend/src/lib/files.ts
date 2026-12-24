import { text } from "../i18n";
import type { Attachment } from "./types";

const MB = 1024 * 1024;
const MAX_BYTES = 8 * MB;
export const MAX_FILES = 10;
const MAX_TEXT = 400_000;
const MAX_IMAGE_SIDE = 1600;
const TEXT_EXTENSIONS =
  /\.(txt|md|csv|tsv|json|xml|ya?ml|toml|ini|log|html?|css|scss|jsx?|tsx?|mjs|cjs|py|rb|php|java|kt|swift|go|rs|c|h|cpp|hpp|cs|sh|sql|r|tex)$/i;
const OFFICE = /\.(doc|xls|ppt)[xm]?$/i;

export const ACCEPT =
  "image/*,application/pdf,text/*,.docx,.xlsx,.xlsm,.pptx,.md,.csv,.json,.xml,.yaml,.yml,.toml,.log,.js,.jsx,.ts,.tsx,.py,.rb,.php,.java,.kt,.swift,.go,.rs,.c,.h,.cpp,.cs,.sh,.sql";

/** Base64 makes files a third bigger, so this compares what's really sent. */
export const fits = (files: Attachment[]) =>
  files.length <= MAX_FILES && files.reduce((sum, file) => sum + file.data.length, 0) <= MAX_BYTES * 1.4;

/** Turns a picked, dropped or pasted file into an attachment, or throws a message to show. */
export async function readFile(file: File): Promise<Attachment> {
  const { name } = file;
  const say = text().files;
  if (file.size > MAX_BYTES) throw new Error(say.tooBig(name));
  const base = { id: crypto.randomUUID(), name, type: file.type, size: file.size };
  const asText = (data: string): Attachment => {
    if (!data.trim()) throw new Error(say.empty(name));
    if (data.length > MAX_TEXT) throw new Error(say.tooLong(name));
    return { ...base, kind: "text", data };
  };

  if (file.type === "application/pdf" || /\.pdf$/i.test(name)) {
    if (!isPdf(await file.arrayBuffer())) throw new Error(say.damaged(name));
    return { ...base, type: "application/pdf", kind: "pdf", data: await toDataUrl(file, "application/pdf") };
  }
  if (OFFICE.test(name)) {
    const bytes = new Uint8Array(await file.arrayBuffer());
    // Old formats and files with a password are both wrapped this way.
    if (bytes[0] === 0xd0 && bytes[1] === 0xcf) throw new Error(say.oldOffice(name));
    // Few people attach these, so the code to read them loads when it's needed.
    const { officeText } = await import("./office");
    let content: string;
    try {
      content = officeText(bytes);
    } catch {
      throw new Error(say.damaged(name));
    }
    return asText(content);
  }
  if (file.type.startsWith("text/") || file.type === "application/json" || TEXT_EXTENSIONS.test(name)) {
    return asText(await file.text());
  }
  if (file.type.startsWith("image/")) {
    try {
      return { ...base, kind: "image", ...(await shrink(file)) };
    } catch {
      throw new Error(say.badImage(name));
    }
  }
  throw new Error(say.unsupported(name));
}

/** A whole PDF ends by saying where its index is. One that was cut short doesn't, or says 0. */
function isPdf(bytes: ArrayBuffer) {
  const raw = new TextDecoder("latin1").decode(bytes);
  return raw.slice(0, 1029).includes("%PDF-") && /startxref\s+[1-9]/.test(raw);
}

/** Phone photos are far larger than a model needs, so big ones are scaled down. */
async function shrink(file: File) {
  const bitmap = await createImageBitmap(file);
  const scale = Math.min(1, MAX_IMAGE_SIDE / Math.max(bitmap.width, bitmap.height));
  if (scale === 1 && /^image\/(png|jpeg|webp|gif)$/.test(file.type)) {
    bitmap.close();
    return { type: file.type, data: await toDataUrl(file, file.type) };
  }
  const canvas = document.createElement("canvas");
  canvas.width = Math.round(bitmap.width * scale);
  canvas.height = Math.round(bitmap.height * scale);
  const context = canvas.getContext("2d")!;
  // JPEG has no transparency; without this, clear areas turn black.
  context.fillStyle = "#fff";
  context.fillRect(0, 0, canvas.width, canvas.height);
  context.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
  bitmap.close();
  return { type: "image/jpeg", data: canvas.toDataURL("image/jpeg", 0.88) };
}

function toDataUrl(file: File, type: string) {
  return new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result as string);
    reader.onerror = () => reject(new Error(text().files.damaged(file.name)));
    reader.readAsDataURL(new Blob([file], { type }));
  });
}

export function download(name: string, content: BlobPart, type = "text/markdown") {
  const url = URL.createObjectURL(new Blob([content], { type }));
  const link = document.createElement("a");
  link.href = url;
  link.download = name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
