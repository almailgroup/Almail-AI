/** Sample replies, used until the Worker is installed. See chat.ts. */
import { text } from "../i18n";
import type { ChatRequest } from "./chat";

const SAMPLE = `\`\`\`python
def greet(name: str) -> str:
    """Return a friendly greeting."""
    return f"Hello, {name}!"

print(greet("Almail"))
\`\`\``;

export async function* previewReply({ messages, tools, signal }: ChatRequest): AsyncGenerator<string> {
  const { preview, tools: toolNames } = text();
  const last = messages.at(-1);
  const asked = last?.text.toLowerCase() ?? "";

  let reply = preview.intro;
  if (/\bcode\b|كود/.test(asked)) reply = `${preview.code}\n\n${SAMPLE}\n\n${preview.codeEnd}`;
  else if (/\btable\b|جدول/.test(asked)) reply = preview.table;
  else if (/\bmath\b|رياضيات/.test(asked)) reply = preview.math;

  const extras = [...(last?.files ?? []).map((file) => file.name), ...tools.map((tool) => toolNames[tool])];
  if (extras.length) reply += `\n\n${preview.extras} ${extras.join(", ")}`;

  await pause(700, signal);
  for (const word of reply.match(/\s*\S+/g) ?? []) {
    yield word;
    await pause(18, signal);
  }
}

function pause(ms: number, signal: AbortSignal) {
  return new Promise<void>((resolve, reject) => {
    signal.throwIfAborted();
    const onAbort = () => {
      clearTimeout(timer);
      reject(signal.reason);
    };
    const timer = setTimeout(() => {
      signal.removeEventListener("abort", onAbort);
      resolve();
    }, ms);
    signal.addEventListener("abort", onAbort, { once: true });
  });
}
