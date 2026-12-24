import type { Attachment } from "./types";

const MAX_BYTES = 10 * 1024 * 1024;
const MAX_IMAGE_SIDE = 1600;
const TEXT_EXTENSIONS =
  /\.(txt|md|csv|tsv|json|xml|ya?ml|toml|ini|log|html?|css|scss|jsx?|tsx?|mjs|cjs|py|rb|php|java|kt|swift|go|rs|c|h|cpp|hpp|cs|sh|sql|r|tex)$/i;

export const ACCEPT =
  "image/*,application/pdf,text/*,.md,.csv,.json,.xml,.yaml,.yml,.toml,.log,.js,.jsx,.ts,.tsx,.py,.rb,.php,.java,.kt,.swift,.go,.rs,.c,.h,.cpp,.cs,.sh,.sql";

/** Turns a picked, dropped or pasted file into an attachment, or throws a message to show. */
export async function readFile(file: File): Promise<Attachment> {
  if (file.size > MAX_BYTES) throw new Error(`${file.name} is over the 10 MB limit.`);
  const base = { id: crypto.randomUUID(), name: file.name, type: file.type, size: file.size };

  if (file.type === "application/pdf") return { ...base, kind: "pdf", data: await toDataUrl(file) };
  if (file.type.startsWith("text/") || file.type === "application/json" || TEXT_EXTENSIONS.test(file.name)) {
    return { ...base, kind: "text", data: await file.text() };
  }
  if (file.type.startsWith("image/")) {
    try {
      return { ...base, kind: "image", ...(await shrink(file)) };
    } catch {
      throw new Error(`${file.name} couldn't be opened. Try a JPG or PNG.`);
    }
  }
  throw new Error(`${file.name} can't be attached. Use an image, a PDF or a text file.`);
}

/** Phone photos are far larger than a model needs, so big ones are scaled down. */
async function shrink(file: File) {
  const bitmap = await createImageBitmap(file);
  const scale = Math.min(1, MAX_IMAGE_SIDE / Math.max(bitmap.width, bitmap.height));
  if (scale === 1 && /png|jpe?g|webp|gif/.test(file.type)) {
    bitmap.close();
    return { type: file.type, data: await toDataUrl(file) };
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

function toDataUrl(file: File) {
  return new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result as string);
    reader.onerror = () => reject(new Error(`${file.name} couldn't be read. Try again.`));
    reader.readAsDataURL(file);
  });
}

export function download(name: string, text: string, type = "text/markdown") {
  const url = URL.createObjectURL(new Blob([text], { type }));
  const link = document.createElement("a");
  link.href = url;
  link.download = name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
