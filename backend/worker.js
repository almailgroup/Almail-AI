/**
 * Almail AI backend: one Cloudflare Worker.
 *
 * It keeps the Gemini key secret, limits how much each visitor can use, and
 * streams answers back to the site. To install it, paste this whole file into
 * the Worker's editor in the Cloudflare dashboard. See README.md.
 *
 * Needs a secret named GEMINI_API_KEY.
 * Works best with a D1 database bound as DB, which makes the limits exact.
 */

const SETTINGS = {
  /** Sites allowed to use this Worker. */
  sites: ["https://almailgroup.github.io", "http://localhost:5173"],

  /** Tried in order. If one is busy or out of free quota, the next one answers. */
  models: ["gemini-3.5-flash-lite", "gemini-3.6-flash", "gemini-3.1-flash-lite"],
  /** The same, for "Think longer". */
  thinkingModels: ["gemini-3.6-flash", "gemini-3.5-flash-lite"],
  /** How long to wait for the first words before trying the next model. */
  waitSeconds: 15,
  thinkingWaitSeconds: 60,

  /** Messages one visitor can send. */
  perMinute: 8,
  perDay: 60,
  /** Messages the whole site can send in a day. */
  sitePerDay: 500,
};

const GEMINI = "https://generativelanguage.googleapis.com/v1beta/models";
const MAX_BODY_BYTES = 14_000_000;
const MAX_MESSAGES = 60;
const MAX_TEXT = 600_000;

const PROMPT = `You are Almail AI, a knowledgeable and direct assistant.

- Lead with the answer. Don't restate the question or open with filler.
- Match the length to the question, and never pad.
- Reply in the language the user writes in, unless they ask for another.
- Use Markdown where structure helps: headings, lists and tables.
- Put code in fenced blocks with a language tag.
- Write math as \\( inline \\) and \\[ display \\].
- If a request is unclear and the readings lead to different answers, ask one short question. Otherwise state your assumption and answer.
- Say plainly when you don't know. Never invent facts, sources, quotes or figures.
- You can read text, images and files the user attaches. You can't browse the web, create images or run code. Say so if asked.`;

export default {
  async fetch(request, env) {
    const origin = request.headers.get("Origin") ?? "";
    const headers = {
      "Access-Control-Allow-Origin": SETTINGS.sites.includes(origin) ? origin : SETTINGS.sites[0],
      "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type",
      "Access-Control-Max-Age": "86400",
      Vary: "Origin",
      "Cache-Control": "no-store",
    };
    const reply = (body, status = 200) => Response.json(body, { status, headers });

    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers });
    // The site asks this first, to know whether a real AI is connected.
    if (request.method === "GET") return reply({ name: "almail-ai", ready: Boolean(env.GEMINI_API_KEY) });
    if (request.method !== "POST") return reply({ error: "failed" }, 405);

    if (!SETTINGS.sites.includes(origin)) return reply({ error: "failed" }, 403);
    if (!env.GEMINI_API_KEY) return reply({ error: "setup" }, 500);
    if (Number(request.headers.get("Content-Length") ?? 0) > MAX_BODY_BYTES) return reply({ error: "too_large" }, 413);

    // Checked before the message is read, so a flood costs as little as possible.
    const refused = await checkLimits(request, env);
    if (refused) return reply({ error: refused }, 429);

    let body;
    try {
      const text = await request.text();
      if (text.length > MAX_BODY_BYTES) return reply({ error: "too_large" }, 413);
      body = buildRequest(JSON.parse(text));
    } catch {
      return reply({ error: "failed" }, 400);
    }

    const stopped = new AbortController();
    const events = answer(body, env.GEMINI_API_KEY, stopped.signal);
    const encoder = new TextEncoder();
    const stream = new ReadableStream({
      async pull(controller) {
        const { value, done } = await events.next();
        if (done) controller.close();
        else controller.enqueue(encoder.encode(`${JSON.stringify(value)}\n`));
      },
      // The visitor pressed Stop or left, so stop Gemini too.
      cancel() {
        stopped.abort();
      },
    });
    return new Response(stream, { headers: { ...headers, "Content-Type": "application/x-ndjson; charset=utf-8" } });
  },
};

/** Turns the site's request into Gemini's format. Throws if it isn't valid. */
function buildRequest({ messages, instructions, think }) {
  if (!Array.isArray(messages) || !messages.length) throw new Error("No messages");

  const contents = [];
  let room = MAX_TEXT;
  // Newest first, so that when a chat is too long it's the start that is dropped.
  for (const message of messages.slice(-MAX_MESSAGES).reverse()) {
    const parts = [];
    for (const file of message.files ?? []) {
      if (file.kind === "text") {
        parts.push({ text: `File "${String(file.name)}":\n${String(file.data)}` });
      } else {
        const match = /^data:(image\/(?:png|jpeg|webp|gif)|application\/pdf);base64,([A-Za-z0-9+/=]+)$/.exec(file.data);
        if (!match) throw new Error("Unsupported file");
        parts.push({ inline_data: { mime_type: match[1], data: match[2] } });
      }
    }
    if (message.text) parts.push({ text: String(message.text) });
    if (!parts.length) continue;

    room -= parts.reduce((sum, part) => sum + (part.text?.length ?? 0), 0);
    if (room < 0 && contents.length) break;

    const role = message.role === "assistant" ? "model" : "user";
    // Gemini wants the two sides to take turns.
    if (contents[0]?.role === role) contents[0].parts.unshift(...parts);
    else contents.unshift({ role, parts });
  }
  if (contents[0]?.role === "model") contents.shift();
  if (contents.at(-1)?.role !== "user") throw new Error("The last message must be the user's");

  const about = String(instructions ?? "").trim().slice(0, 2000);
  const system =
    `${PROMPT}\n\nToday's date is ${new Date().toISOString().slice(0, 10)}.` +
    (about ? `\n\nThe user set these instructions for how you should reply:\n${about}` : "");

  return {
    think: think === true,
    payload: {
      system_instruction: { parts: [{ text: system }] },
      contents,
      generationConfig: {
        maxOutputTokens: think === true ? 32768 : 16384,
        thinkingConfig: { thinkingLevel: think === true ? "high" : "low" },
      },
    },
  };
}

/** Yields {type:"text"} pieces, then {type:"done"} or {type:"error"}. */
async function* answer({ payload, think }, key, stopped) {
  const models = think ? SETTINGS.thinkingModels : SETTINGS.models;
  const wait = (think ? SETTINGS.thinkingWaitSeconds : SETTINGS.waitSeconds) * 1000;
  let problem = "busy";

  for (const model of models) {
    const attempt = new AbortController();
    const abort = () => attempt.abort();
    stopped.addEventListener("abort", abort);
    const timer = setTimeout(abort, wait);
    let started = false;
    let finish;
    try {
      const response = await fetch(`${GEMINI}/${model}:streamGenerateContent?alt=sse`, {
        method: "POST",
        headers: { "Content-Type": "application/json", "x-goog-api-key": key },
        body: JSON.stringify(payload),
        signal: attempt.signal,
      });
      if (!response.ok) {
        // Shows up under Logs in the Cloudflare dashboard.
        console.error(model, response.status, (await response.text()).slice(0, 500));
        problem = response.status === 429 ? "quota" : response.status >= 500 ? "busy" : "failed";
        continue;
      }
      for await (const chunk of readEvents(response.body)) {
        if (chunk.promptFeedback?.blockReason) finish = "BLOCKED";
        const candidate = chunk.candidates?.[0];
        finish = candidate?.finishReason ?? finish;
        for (const part of candidate?.content?.parts ?? []) {
          if (!part.text || part.thought) continue;
          started = true;
          clearTimeout(timer);
          yield { type: "text", text: part.text };
        }
      }
      if (started) {
        yield finish === "STOP" ? { type: "done" } : { type: "error", code: "cut" };
        return;
      }
      if (finish && finish !== "STOP" && finish !== "MAX_TOKENS") {
        yield { type: "error", code: "blocked" };
        return;
      }
      problem = "busy";
    } catch (error) {
      if (stopped.aborted) return;
      console.error(model, String(error));
      if (started) {
        yield { type: "error", code: "cut" };
        return;
      }
      problem = "busy";
    } finally {
      clearTimeout(timer);
      stopped.removeEventListener("abort", abort);
      // Also reached when the visitor leaves part-way through.
      attempt.abort();
    }
  }
  yield { type: "error", code: problem };
}

/** Reads the `data:` lines of a server-sent event stream. */
async function* readEvents(body) {
  const decoder = new TextDecoder();
  let buffer = "";
  const parse = (line) => (line.startsWith("data:") ? JSON.parse(line.slice(5)) : null);
  for await (const bytes of body) {
    buffer += decoder.decode(bytes, { stream: true });
    const lines = buffer.split(/\r?\n/);
    buffer = lines.pop();
    for (const line of lines) {
      const event = parse(line);
      if (event) yield event;
    }
  }
  const event = parse(buffer.trim());
  if (event) yield event;
}

/* Limits ------------------------------------------------------------------ */

/** Returns "limit" or "quota" if this message should be refused. */
async function checkLimits(request, env) {
  const now = new Date();
  const day = now.toISOString().slice(0, 10);
  const visitor = await visitorId(request, day, env.GEMINI_API_KEY);
  // The visitor's own limits come first, so one visitor can't use up the site's.
  const checks = [
    [`${visitor}:${now.toISOString().slice(0, 16)}`, SETTINGS.perMinute, "limit"],
    [`${visitor}:${day}`, SETTINGS.perDay, "limit"],
    [`site:${day}`, SETTINGS.sitePerDay, "quota"],
  ];
  for (const [name, most, refusal] of checks) {
    if ((await count(env, name, day)) > most) return refusal;
  }
  return null;
}

/** A scrambled form of the visitor's address that changes daily. The address itself is never stored. */
async function visitorId(request, day, secret) {
  let address = request.headers.get("CF-Connecting-IP") ?? "unknown";
  // One home or phone has a whole range of IPv6 addresses, which share the first half.
  if (address.includes(":")) address = ipv6Network(address);
  const bytes = new TextEncoder().encode(`${day}|${address}|${secret}`);
  const hash = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(hash, 0, 12), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function ipv6Network(address) {
  const [start, end] = address.split("::");
  const head = start ? start.split(":") : [];
  const tail = end ? end.split(":") : [];
  const middle = address.includes("::") ? Array(Math.max(0, 8 - head.length - tail.length)).fill("0") : [];
  return [...head, ...middle, ...tail].slice(0, 4).map((part) => parseInt(part, 16).toString(16)).join(":");
}

const memory = new Map();
let tableReady = false;

/** Adds one to a counter and returns its new value. */
async function count(env, name, day) {
  if (env.DB) {
    try {
      if (!tableReady) {
        await env.DB.prepare("CREATE TABLE IF NOT EXISTS usage (name TEXT PRIMARY KEY, day TEXT, used INTEGER)").run();
        await env.DB.prepare("DELETE FROM usage WHERE day < ?").bind(day).run();
        tableReady = true;
      }
      const row = await env.DB.prepare(
        "INSERT INTO usage (name, day, used) VALUES (?, ?, 1) ON CONFLICT (name) DO UPDATE SET used = used + 1 RETURNING used",
      ).bind(name, day).first();
      return row.used;
    } catch (error) {
      console.error("The usage database failed, so counting in memory", String(error));
    }
  }
  // Without a database each Cloudflare location counts on its own, and starts
  // again when it restarts. That stops floods but isn't an exact limit.
  if (memory.size > 20_000) memory.clear();
  const used = (memory.get(name) ?? 0) + 1;
  memory.set(name, used);
  return used;
}
