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
  /** Sites allowed to use this Worker. The last one is the iPhone app. */
  sites: ["https://almailgroup.github.io", "http://localhost:5173", "app://almail-ai"],

  /** Tried in order. If one is busy or out of free quota, the next one answers. */
  models: ["gemini-3.5-flash-lite", "gemini-3.6-flash", "gemini-3.1-flash-lite"],
  /** The same, for "Think longer". */
  thinkingModels: ["gemini-helium", "gemini-3.8-flash", "gemini-3.6-flash", "gemini-3.5-flash-lite"],
  /** How long a model may stay silent before the next one is tried. Thinking out loud isn't silence. */
  waitSeconds: 20,
  thinkingWaitSeconds: 45,
  /** How long to look for an answer before giving up. */
  giveUpSeconds: 50,
  thinkingGiveUpSeconds: 240,

  /** Messages one visitor can send. */
  perMinute: 8,
  perDay: 60,
  /** Messages from one internet address, which a whole office may share. */
  addressPerMinute: 30,
  addressPerDay: 200,
  /** Messages the whole site can send in a day. */
  sitePerDay: 500,
};

const VERSION = 2;
const GEMINI = "https://generativelanguage.googleapis.com/v1beta/models";
const MAX_BODY_BYTES = 14_000_000;
const MAX_MESSAGES = 60;
const MAX_TEXT = 600_000;
/** Something is sent at least this often, so the visitor knows it's still working. */
const HEARTBEAT_MS = 5000;

const PROMPT = `You are Almail AI, a knowledgeable and direct assistant.

- Lead with the answer. Don't restate the question or open with filler.
- Match the length to the question, and never pad.
- Reply in the language the user writes in, unless they ask for another.
- Use Markdown where structure helps: headings, lists and tables.
- Put code in fenced blocks with a language tag.
- Write math as \\( inline \\) and \\[ display \\].
- If a request is unclear and the readings lead to different answers, ask one short question. Otherwise state your assumption and answer.
- Say plainly when you don't know. Never invent facts, sources, quotes or figures.
- You can read text, images and files the user attaches. You can't browse the web or create images. Say so if asked.`;

const CAN_CALCULATE = `
- You can run Python. Use it to work out anything with an exact answer, such as counting, arithmetic, dates or logic, and check the result before you give it. Explain the method in words. Don't mention the tool.`;
const CAN_NOT_CALCULATE = `
- You can't run code. For anything that needs careful counting or long arithmetic, work through it step by step before giving the answer. If you still aren't certain, say so.`;
const SUGGEST_THINKING = ` Then mention that turning on "Think longer" in the + menu lets you calculate it exactly.`;

export default {
  async fetch(request, env) {
    const origin = request.headers.get("Origin") ?? "";
    const headers = {
      "Access-Control-Allow-Origin": SETTINGS.sites.includes(origin) ? origin : SETTINGS.sites[0],
      "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type, X-Visitor",
      "Access-Control-Max-Age": "86400",
      Vary: "Origin",
      "Cache-Control": "no-store",
    };
    const reply = (body, status = 200) => Response.json(body, { status, headers });
    const refuse = (error, status, more) => reply({ error, ...more }, status);

    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers });
    // The site asks this first, to know whether a real AI is connected.
    if (request.method === "GET") {
      return reply({ name: "almail-ai", ready: Boolean(env.GEMINI_API_KEY), version: VERSION });
    }
    if (request.method !== "POST") return refuse("failed", 405);

    if (!SETTINGS.sites.includes(origin)) return refuse("failed", 403);
    if (!env.GEMINI_API_KEY) return refuse("setup", 500);
    if (Number(request.headers.get("Content-Length") ?? 0) > MAX_BODY_BYTES) return refuse("too_large", 413);

    // Checked before the message is read, so a flood costs as little as possible.
    const { refused, retryAfter, left } = await checkLimits(request, env);
    if (refused) return refuse(refused, 429, { retryAfter });

    let ask;
    try {
      const text = await request.text();
      if (text.length > MAX_BODY_BYTES) return refuse("too_large", 413);
      ask = buildRequest(JSON.parse(text));
    } catch (error) {
      console.error("Bad request:", String(error).slice(0, 200));
      return refuse("failed", 400);
    }

    const stopped = new AbortController();
    const encoder = new TextEncoder();
    let heartbeat;
    const stream = new ReadableStream({
      start(controller) {
        const send = (event) => {
          if (!stopped.signal.aborted) controller.enqueue(encoder.encode(`${JSON.stringify(event)}\n`));
        };
        let state = "waiting";
        send({ type: "start", left });
        heartbeat = setInterval(() => state && send({ type: "status", state }), HEARTBEAT_MS);
        (async () => {
          for await (const event of answer(ask, env.GEMINI_API_KEY, stopped.signal)) {
            state = event.state; // None once there are words.
            send(event);
          }
        })()
          .catch((error) => {
            console.error("Unexpected:", String(error));
            send({ type: "error", code: "failed" });
          })
          .finally(() => {
            clearInterval(heartbeat);
            if (!stopped.signal.aborted) controller.close();
          });
      },
      // The visitor pressed Stop or left, so stop Gemini too.
      cancel() {
        clearInterval(heartbeat);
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
  let hasPdf = false;
  let room = MAX_TEXT;
  // Newest first, so that when a chat is too long it's the start that is dropped.
  for (const message of messages.slice(-MAX_MESSAGES).reverse()) {
    const parts = [];
    for (const file of message.files ?? []) {
      if (file.kind === "text") {
        parts.push({ text: `File "${String(file.name)}":\n${String(file.data)}` });
      } else {
        // Only the start is checked, because reading 8 MB twice is slow. Gemini checks the rest.
        const data = String(file.data);
        const match = /^data:(image\/(?:png|jpeg|webp|gif)|application\/pdf);base64,(?=[A-Za-z0-9+/])/.exec(data.slice(0, 64));
        if (!match) throw new Error("Unsupported file");
        hasPdf ||= match[1] === "application/pdf";
        parts.push({ text: `File "${String(file.name ?? "")}":` }, { inline_data: { mime_type: match[1], data: data.slice(match[0].length) } });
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

  think = think === true;
  const about = String(instructions ?? "").trim().slice(0, 2000);
  return {
    think,
    // Gemini won't calculate when a PDF is attached.
    calculates: think && !hasPdf,
    /** Long chats take a while to turn into text, so call this as little as possible. */
    toBody: (calculates) =>
      JSON.stringify({
        system_instruction: {
          parts: [{
            text:
              PROMPT +
              (calculates ? CAN_CALCULATE : CAN_NOT_CALCULATE + (think ? "" : SUGGEST_THINKING)) +
              `\n\nToday's date is ${new Date().toISOString().slice(0, 10)}.` +
              (about ? `\n\nThe user set these instructions for how you should reply:\n${about}` : ""),
          }],
        },
        contents,
        ...(calculates ? { tools: [{ code_execution: {} }] } : {}),
        generationConfig: {
          maxOutputTokens: think ? 65536 : 16384,
          thinkingConfig: { thinkingLevel: think ? "high" : "low", includeThoughts: true },
        },
      }),
  };
}

/** Endings that mean Gemini won't answer. Any other odd ending is worth another try. */
const BLOCKED = ["SAFETY", "RECITATION", "LANGUAGE", "BLOCKLIST", "PROHIBITED_CONTENT", "SPII", "ESCALATION", "PUP_LIMITED_DISABLED"];
/** If every model fails for its own reason, the visitor hears the most useful one. */
const PROBLEMS = ["slow", "busy", "quota", "setup", "failed"];

/** Models to leave alone until a time, because they just failed. */
const resting = new Map();
const REST_SECONDS = { quota: 60, slow: 60, busy: 15 };

/** Yields {type:"text"} and {type:"status"} events, then {type:"done"} or {type:"error"}. */
async function* answer({ think, calculates, toBody }, key, stopped) {
  const all = think ? SETTINGS.thinkingModels : SETTINGS.models;
  const awake = all.filter((model) => !(resting.get(model) > Date.now()));
  // If every model is resting, try them anyway.
  const models = awake.length ? awake : all;
  const wait = (think ? SETTINGS.thinkingWaitSeconds : SETTINGS.waitSeconds) * 1000;
  const deadline = Date.now() + (think ? SETTINGS.thinkingGiveUpSeconds : SETTINGS.giveUpSeconds) * 1000;
  const problems = new Set();
  let body = toBody(calculates);

  for (let index = 0; index < models.length; index++) {
    const model = models[index];
    const left = deadline - Date.now();
    if (left <= 0) {
      problems.add("slow");
      break;
    }
    if (index) yield { type: "status", state: "waiting" };

    const attempt = new AbortController();
    const abort = () => attempt.abort();
    stopped.addEventListener("abort", abort);
    if (stopped.aborted) return;
    const began = Date.now();
    let quiet;
    let late = false;
    let heard = false;
    const giveUp = () => {
      late = true;
      abort();
    };
    // Each sign of life starts the wait again. Until there are words, the deadline still counts.
    const alive = (started) => {
      clearTimeout(quiet);
      quiet = setTimeout(giveUp, started ? wait : Math.min(wait, Math.max(0, deadline - Date.now())));
    };
    // Shows up under Logs in the Cloudflare dashboard. Never what was said.
    const log = (outcome, detail = "") => console.log(JSON.stringify({ model, think, outcome, seconds: (Date.now() - began) / 1000, detail: String(detail).slice(0, 300) }));
    const rest = (problem, seconds = REST_SECONDS[problem]) => {
      problems.add(problem);
      resting.set(model, Date.now() + seconds * 1000);
    };

    let started = false;
    let finish;
    let state;
    try {
      alive(false);
      const response = await fetch(`${GEMINI}/${model}:streamGenerateContent?alt=sse`, {
        method: "POST",
        headers: { "Content-Type": "application/json", "x-goog-api-key": key },
        body,
        signal: attempt.signal,
      });
      if (!response.ok) {
        const detail = await response.text();
        log(response.status, detail);
        if (response.status === 401 || detail.includes("API_KEY_INVALID")) {
          // Another model can't fix a wrong key.
          problems.add("setup");
          break;
        }
        if (response.status === 400 && calculates) {
          // Some files can't be combined with calculating, so ask the same model without it.
          calculates = false;
          body = toBody(false);
          index--;
        } else if (response.status === 429) rest("quota", detail.includes("PerDay") ? 3600 : 60);
        else if (response.status >= 500) rest("busy");
        else problems.add(response.status === 403 ? "setup" : "failed");
        continue;
      }
      for await (const chunk of readEvents(response.body)) {
        heard = true;
        alive(started);
        if (chunk.error) throw new Error(`${chunk.error.code} ${chunk.error.message}`);
        if (chunk.promptFeedback?.blockReason) finish = "SAFETY";
        const candidate = chunk.candidates?.[0];
        finish = candidate?.finishReason ?? finish;
        for (const part of candidate?.content?.parts ?? []) {
          const doing = part.executableCode ? "calculating" : part.thought || part.codeExecutionResult ? "thinking" : null;
          if (doing && doing !== state) {
            state = doing;
            yield { type: "status", state };
          }
          if (!part.text || part.thought) continue;
          started = true;
          alive(true);
          state = undefined;
          yield { type: "text", text: part.text };
        }
      }
      log(finish ?? "no ending");
      if (BLOCKED.includes(finish)) {
        yield { type: "error", code: "blocked" };
        return;
      }
      if (started) {
        yield finish === "STOP" ? { type: "done" } : { type: "error", code: "cut" };
        return;
      }
      problems.add(finish === "MAX_TOKENS" ? "slow" : "busy");
    } catch (error) {
      if (stopped.aborted) return;
      log(late ? "too slow" : "error", error);
      if (started) {
        yield { type: "error", code: "cut" };
        return;
      }
      // Thinking for too long is the question's fault. Saying nothing at all is the model's.
      if (heard) problems.add(late ? "slow" : "busy");
      else rest(late ? "slow" : "busy");
    } finally {
      clearTimeout(quiet);
      stopped.removeEventListener("abort", abort);
      // Also reached when the visitor leaves part-way through.
      attempt.abort();
    }
  }
  yield { type: "error", code: PROBLEMS.find((problem) => problems.has(problem)) ?? "busy" };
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

/**
 * Counts this message. Returns how many the visitor has left today, or why it's
 * refused ("limit" for this minute, "daily" for today, "quota" for the whole
 * site) and how many seconds until that ends.
 */
async function checkLimits(request, env) {
  const now = new Date();
  const day = now.toISOString().slice(0, 10);
  const minute = now.toISOString().slice(0, 16);
  const toMinute = 60 - now.getUTCSeconds();
  const toDay = Math.ceil((Date.parse(day) + 86_400_000 - now.getTime()) / 1000);
  const address = await scramble(networkOf(request), day, env.GEMINI_API_KEY);

  // Always in memory: inventing visitors must not be able to fill the database.
  if (remember(`${address}:${minute}`) > SETTINGS.addressPerMinute) return { refused: "limit", retryAfter: toMinute };

  // People in one office share an address, so each browser also sends a random
  // number of its own. It could be faked, which is why addresses have limits too.
  const id = request.headers.get("X-Visitor") ?? "";
  const visitor = /^[\w-]{16,64}$/.test(id) ? await scramble(`${networkOf(request)}|${id}`, day, env.GEMINI_API_KEY) : address;

  // The visitor's own limits come first, so one visitor can't use up everyone's.
  if ((await count(env, `v:${visitor}:${minute}`, day)) > SETTINGS.perMinute) return { refused: "limit", retryAfter: toMinute };
  const today = await count(env, `v:${visitor}:${day}`, day);
  if (today > SETTINGS.perDay) return { refused: "daily", retryAfter: toDay };
  if ((await count(env, `a:${address}:${day}`, day)) > SETTINGS.addressPerDay) return { refused: "daily", retryAfter: toDay };
  if ((await count(env, `site:${day}`, day)) > SETTINGS.sitePerDay) return { refused: "quota", retryAfter: toDay };
  return { left: SETTINGS.perDay - today };
}

function networkOf(request) {
  const address = request.headers.get("CF-Connecting-IP") ?? "unknown";
  // One home or phone has a whole range of IPv6 addresses, which share the first half.
  return address.includes(":") ? ipv6Network(address) : address;
}

/** Changes daily and can't be turned back, so addresses are never stored. */
async function scramble(value, day, secret) {
  const bytes = new TextEncoder().encode(`${day}|${value}|${secret}`);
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
  return remember(name);
}

/**
 * Without a database each Cloudflare location counts on its own, and starts
 * again when it restarts. That stops floods but isn't an exact limit.
 */
function remember(name) {
  if (memory.size > 20_000) memory.clear();
  const used = (memory.get(name) ?? 0) + 1;
  memory.set(name, used);
  return used;
}
