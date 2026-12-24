/** Stand-in replies, used until a backend is connected. See chat.ts. */
import { TOOLS } from "../lib/tools";
import type { ChatRequest } from "./chat";

const INTRO =
  "I'm not connected to an AI model yet, so I can't answer that. The rest of the app is ready to try.\n\n" +
  "To see how answers will look, ask me for **code**, a **table**, or some **math**.";

const CODE = `Here's a sample code block. Use **Copy** to grab it.

\`\`\`python
def greet(name: str) -> str:
    """Return a friendly greeting."""
    return f"Hello, {name}!"

print(greet("Almail"))
\`\`\`

Short pieces of code, like \`greet()\`, sit inside the sentence.`;

const TABLE = `Here's a sample table.

| Plan | Best for | Seats |
| :-- | :-- | --: |
| Solo | One person getting started | 1 |
| Team | A small group sharing work | 10 |
| Company | Everyone, with admin controls | 100 |

And a sample list:

1. Pick the plan that fits today.
2. Invite the people you work with.
3. Change it whenever you need to.`;

const MATH = `Here's some sample math. The quadratic formula solves \\(ax^2 + bx + c = 0\\):

\\[
x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}
\\]`;

export async function* previewReply({ messages, tools, signal }: ChatRequest): AsyncGenerator<string> {
  const last = messages.at(-1);
  const text = last?.text.toLowerCase() ?? "";

  let reply = INTRO;
  if (/\bcode\b/.test(text)) reply = CODE;
  else if (/\btable\b/.test(text)) reply = TABLE;
  else if (/\bmath\b/.test(text)) reply = MATH;

  const extras = [
    ...(last?.files ?? []).map((file) => file.name),
    ...tools.map((tool) => TOOLS[tool].label),
  ];
  if (extras.length) reply += `\n\nYour message also included: ${extras.join(", ")}.`;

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
