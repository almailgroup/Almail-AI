// Run from this folder with: node --test
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { afterEach, mock, test } from "node:test";
import worker from "./worker.js";

// Hold the clock still, so the per-minute limit can't reset half way through.
mock.timers.enable({ apis: ["Date"], now: Date.now() });

const SITE = "https://almailgroup.github.io";
const realFetch = globalThis.fetch;
console.error = () => {};
afterEach(() => {
  globalThis.fetch = realFetch;
});

let visitors = 0;
const post = (body, { ip = `10.0.0.${++visitors}`, origin = SITE, env = {} } = {}) =>
  worker.fetch(
    new Request("https://worker.test/", {
      method: "POST",
      headers: { Origin: origin, "CF-Connecting-IP": ip, "Content-Type": "application/json" },
      body: typeof body === "string" ? body : JSON.stringify(body),
    }),
    { GEMINI_API_KEY: "secret-key", ...env },
  );
const hello = { messages: [{ role: "user", text: "Hello" }] };
const events = async (response) => (await response.text()).trim().split("\n").map((line) => JSON.parse(line));
const sse = (...chunks) => new Response(chunks.map((chunk) => `data: ${JSON.stringify(chunk)}\r\n\r\n`).join(""));
const says = (text, finishReason) => ({ candidates: [{ content: { role: "model", parts: [{ text }] }, finishReason }] });

/** Stands in for Gemini, and records what it was asked. */
function gemini(...answers) {
  const calls = [];
  globalThis.fetch = async (url, init) => {
    calls.push({ url: String(url), headers: init.headers, body: JSON.parse(init.body), signal: init.signal });
    const next = answers[Math.min(calls.length, answers.length) - 1];
    return typeof next === "function" ? next(init) : next;
  };
  return calls;
}

/** The small part of D1 the Worker uses, on a real SQLite database. */
function d1() {
  const db = new DatabaseSync(":memory:");
  const statement = (sql, values = []) => ({
    bind: (...next) => statement(sql, next),
    run: async () => db.prepare(sql).run(...values),
    first: async () => db.prepare(sql).get(...values),
  });
  return { prepare: (sql) => statement(sql) };
}

test("streams the answer and leaves out the model's private thinking", async () => {
  const thought = { candidates: [{ content: { parts: [{ text: "hmm", thought: true }] } }] };
  const calls = gemini(() => sse(thought, says("Hel"), says("lo مرحبا", "STOP")));
  const response = await post(hello);
  assert.equal(response.headers.get("Access-Control-Allow-Origin"), SITE);
  assert.deepEqual(await events(response), [{ type: "text", text: "Hel" }, { type: "text", text: "lo مرحبا" }, { type: "done" }]);
  assert.match(calls[0].url, /gemini-3\.5-flash-lite:streamGenerateContent\?alt=sse$/);
  assert.equal(calls[0].headers["x-goog-api-key"], "secret-key");
});

test("puts an answer back together when it arrives in awkward pieces", async () => {
  const bytes = new TextEncoder().encode(`data: ${JSON.stringify(says("سلام", "STOP"))}`);
  gemini(() => new Response(new ReadableStream({
    start(controller) {
      for (const byte of bytes) controller.enqueue(Uint8Array.of(byte));
      controller.close();
    },
  })));
  assert.deepEqual(await events(await post(hello)), [{ type: "text", text: "سلام" }, { type: "done" }]);
});

test("sends history, files and instructions in Gemini's format", async () => {
  const calls = gemini(() => sse(says("ok", "STOP")));
  await events(await post({
    instructions: "Be brief",
    think: true,
    messages: [
      { role: "assistant", text: "orphan" },
      { role: "user", text: "one" },
      { role: "user", text: "two", files: [{ kind: "image", name: "a.png", data: "data:image/png;base64,AAAA" }] },
      { role: "assistant", text: "three" },
      { role: "user", text: "four", files: [{ kind: "text", name: "n.txt", data: "notes" }] },
    ],
  }));
  const { body, url } = calls[0];
  assert.deepEqual(body.contents, [
    { role: "user", parts: [{ text: "one" }, { inline_data: { mime_type: "image/png", data: "AAAA" } }, { text: "two" }] },
    { role: "model", parts: [{ text: "three" }] },
    { role: "user", parts: [{ text: 'File "n.txt":\nnotes' }, { text: "four" }] },
  ]);
  assert.match(body.system_instruction.parts[0].text, /Be brief/);
  assert.equal(body.generationConfig.thinkingConfig.thinkingLevel, "high");
  assert.match(url, /gemini-3\.6-flash/);
});

test("moves to the next model when one is busy, and says when all are out", async () => {
  const calls = gemini(new Response("busy", { status: 503 }), () => sse(says("ok", "STOP")));
  assert.deepEqual(await events(await post(hello)), [{ type: "text", text: "ok" }, { type: "done" }]);
  assert.equal(calls.length, 2);
  gemini(() => new Response("{}", { status: 429 }));
  assert.deepEqual(await events(await post(hello)), [{ type: "error", code: "quota" }]);
});

test("reports blocked and cut-off answers", async () => {
  gemini(() => sse({ promptFeedback: { blockReason: "SAFETY" } }));
  assert.deepEqual(await events(await post(hello)), [{ type: "error", code: "blocked" }]);
  gemini(() => sse(says("half", "MAX_TOKENS")));
  assert.deepEqual((await events(await post(hello))).at(-1), { type: "error", code: "cut" });
});

test("pressing Stop also stops Gemini", async () => {
  const calls = gemini((init) => new Response(new ReadableStream({
    start(controller) {
      controller.enqueue(new TextEncoder().encode(`data: ${JSON.stringify(says("first"))}\n\n`));
      init.signal.addEventListener("abort", () => controller.error(new Error("aborted")));
    },
  })));
  const reader = (await post(hello)).body.getReader();
  await reader.read();
  await reader.cancel();
  assert.equal(calls[0].signal.aborted, true);
});

test("refuses other sites, broken requests and unsafe files", async () => {
  const calls = gemini(() => sse(says("ok", "STOP")));
  assert.equal((await post(hello, { origin: "https://evil.example" })).status, 403);
  assert.equal((await post("not json")).status, 400);
  assert.equal((await post({ messages: [] })).status, 400);
  assert.equal((await post({ messages: [{ role: "assistant", text: "x" }] })).status, 400);
  assert.equal((await post({ messages: [{ role: "user", files: [{ kind: "image", data: "https://x/y.png" }] }] })).status, 400);
  assert.equal((await post(hello, { env: { GEMINI_API_KEY: "" } })).status, 500);
  assert.equal(calls.length, 0);
});

for (const [name, env] of [["in memory", {}], ["with a database", { DB: d1() }]]) {
  test(`limits each visitor on their own, ${name}`, async () => {
    gemini(() => sse(says("ok", "STOP")));
    const send = (ip) => post(hello, { ip, env });
    // Two addresses from the same home connection count as one visitor.
    const home = (n) => `2001:db8:${name.length}:1::${n}`;
    const statuses = [];
    for (let i = 1; i <= 9; i++) statuses.push((await send(home(i))).status);
    assert.deepEqual(statuses, [200, 200, 200, 200, 200, 200, 200, 200, 429]);
    assert.equal((await send(`192.0.2.${name.length}`)).status, 200);
  });
}

test("tells the site it is ready, without revealing the key", async () => {
  const response = await worker.fetch(new Request("https://worker.test/", { headers: { Origin: SITE } }), { GEMINI_API_KEY: "secret-key" });
  assert.deepEqual(await response.json(), { name: "almail-ai", ready: true });
});
