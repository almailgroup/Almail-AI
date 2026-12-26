// Run from this folder with: node --test
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { afterEach, beforeEach, mock, test } from "node:test";
import worker from "./worker.js";

// Hold the clock still, so the per-minute limit can't reset half way through.
mock.timers.enable({ apis: ["Date"], now: Date.now() });

const SITE = "https://almailgroup.github.io";
const realFetch = globalThis.fetch;
console.error = console.log = () => {};
afterEach(() => {
  globalThis.fetch = realFetch;
});

// Models that fail are left alone for a while, so time moves on between tests.
beforeEach(() => mock.timers.tick(2 * 3600_000));

let visitors = 0;
const post = (body, { ip = `10.0.0.${++visitors}`, origin = SITE, env = {}, visitor } = {}) =>
  worker.fetch(
    new Request("https://worker.test/", {
      method: "POST",
      headers: { Origin: origin, "CF-Connecting-IP": ip, "Content-Type": "application/json", ...(visitor ? { "X-Visitor": visitor } : {}) },
      body: typeof body === "string" ? body : JSON.stringify(body),
    }),
    { GEMINI_API_KEY: "secret-key", ...env },
  );
const hello = { messages: [{ role: "user", text: "Hello" }] };
/** What the visitor is told, without the first line and the progress reports. */
const all = async (response) => (await response.text()).trim().split("\n").map((line) => {
  const { model, ...event } = JSON.parse(line);
  return event;
});
const events = async (response) => (await all(response)).filter(({ type }) => type !== "start" && type !== "status").map(({ searches, ...event }) => event);
const sse = (...chunks) => new Response(chunks.map((chunk) => `data: ${JSON.stringify(chunk)}\r\n\r\n`).join(""));
const says = (text, finishReason) => ({ candidates: [{ content: { role: "model", parts: [{ text }] }, finishReason }] });

/** Stands in for Gemini, and records what it was asked. */
function gemini(...answers) {
  const calls = [];
  globalThis.fetch = async (url, init) => {
    calls.push({ url: String(url), headers: init.headers, body: JSON.parse(new TextDecoder().decode(init.body)), signal: init.signal });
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
  assert.deepEqual(body.tools[0], { code_execution: {} });
  assert.equal(body.tools[1].function_declarations[0].name, "search_web");
  assert.equal(body.tool_config.include_server_side_tool_invocations, true);
  assert.deepEqual(body.contents, [
    { role: "user", parts: [{ text: "one" }, { text: 'File "a.png":' }, { inline_data: { mime_type: "image/png", data: "AAAA" } }, { text: "two" }] },
    { role: "model", parts: [{ text: "three" }] },
    { role: "user", parts: [{ text: 'File "n.txt":\nnotes' }, { text: "four" }] },
  ]);
  assert.match(body.system_instruction.parts[0].text, /Be brief/);
  assert.equal(body.generationConfig.thinkingConfig.thinkingLevel, "high");
  assert.equal(body.generationConfig.thinkingConfig.includeThoughts, true);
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
  assert.deepEqual(await response.json(), { name: "almail-ai", ready: true, version: 8, search: "wikipedia" });
});

test("each person in an office has their own limit, and the office has one too", async () => {
  gemini(() => sse(says("ok", "STOP")));
  const ip = "198.51.100.7";
  const person = (n) => `visitor-number-${String(n).padStart(4, "0")}`;
  const send = async (n) => (await post(hello, { ip, visitor: person(n) })).status;
  for (let i = 0; i < 8; i++) assert.equal(await send(1), 200);
  assert.equal(await send(1), 429);
  assert.equal(await send(2), 200);
  // Making up new visitors doesn't get past the address's own limit.
  let answered = 0;
  for (let n = 3; n < 60; n++) answered += (await send(n)) === 200;
  assert.equal(answered, 20);
});

test("says which limit was reached, when it ends, and how many messages are left", async () => {
  gemini(() => sse(says("ok", "STOP")));
  const env = { DB: d1() };
  const visitor = "a-steady-visitor-1";
  const send = () => post(hello, { ip: "198.51.100.8", visitor, env });
  assert.deepEqual((await all(await send()))[0], { type: "start", left: 59 });
  for (let i = 0; i < 7; i++) await send();
  const minute = await (await send()).json();
  assert.equal(minute.error, "limit");
  assert.ok(minute.retryAfter > 0 && minute.retryAfter <= 60);
  let last;
  for (let i = 0; i < 60; i++) {
    mock.timers.tick(61_000);
    last = await send();
  }
  const { error, retryAfter } = await last.json();
  assert.equal(error, "daily");
  assert.ok(retryAfter > 60 && retryAfter <= 86_400);
});

test("reports thinking and calculating, but never shows the code", async () => {
  const parts = (...parts) => ({ candidates: [{ content: { parts } }] });
  gemini(() => sse(
    parts({ text: "plan", thought: true }),
    parts({ executableCode: { language: "PYTHON", code: "print(6*7)" } }),
    parts({ codeExecutionResult: { outcome: "OUTCOME_OK", output: "42" } }),
    says("It's 42.", "STOP"),
  ));
  assert.deepEqual((await all(await post({ ...hello, think: true }))).slice(1), [
    { type: "status", state: "thinking" },
    { type: "status", state: "calculating" },
    { type: "status", state: "thinking" },
    { type: "text", text: "It's 42." },
    { type: "done" },
  ]);
});

test("doesn't offer calculating with a PDF, and does without if Gemini objects", async () => {
  const pdf = { kind: "pdf", name: "a.pdf", data: "data:application/pdf;base64,JVBERg==" };
  let calls = gemini(() => sse(says("ok", "STOP")));
  await events(await post({ messages: [{ role: "user", text: "Read", files: [pdf] }], think: true }));
  const canCalculate = ({ body }) => (body.tools ?? []).some((tool) => tool.code_execution);
  assert.equal(canCalculate(calls[0]), false);
  calls = gemini(new Response('{"error":{"code":400}}', { status: 400 }), () => sse(says("ok", "STOP")));
  assert.deepEqual(await events(await post({ ...hello, think: true })), [{ type: "text", text: "ok" }, { type: "done" }]);
  assert.equal(calls[0].url, calls[1].url);
  assert.deepEqual(calls.map(canCalculate), [true, false]);
});

test("a wrong key is reported at once, and errors inside an answer count", async () => {
  const calls = gemini(() => new Response("API_KEY_INVALID", { status: 400 }));
  assert.deepEqual(await events(await post(hello)), [{ type: "error", code: "setup" }]);
  assert.equal(calls.length, 1);
  gemini(() => sse({ error: { code: 429, message: "slow down" } }));
  assert.deepEqual(await events(await post(hello)), [{ type: "error", code: "busy" }]);
});

test("leaves a model that is out of quota alone for a while", async () => {
  const calls = gemini(new Response("PerDay", { status: 429 }), () => sse(says("ok", "STOP")));
  await events(await post(hello));
  await events(await post(hello));
  const [first, second, third] = calls.map(({ url }) => url);
  assert.notEqual(first, second);
  assert.equal(third, second);
});

/** From here on the clock moves only when a test says so. */
const seconds = async (count) => {
  for (let i = 0; i < count; i++) {
    mock.timers.tick(1000);
    for (let j = 0; j < 6; j++) await new Promise((resolve) => setImmediate(resolve));
  }
};
/** The clock mustn't start before the Worker has asked its first model. */
const begun = async (calls) => {
  while (!calls.length) await new Promise((resolve) => setImmediate(resolve));
};
/** Answers on a timetable: [[second, chunk], …]. Closes after the last one if it has an ending. */
const timed = (...plan) => (init) => new Promise((resolve, reject) => {
  init.signal.addEventListener("abort", () => reject(new Error("aborted")));
  let controller;
  const open = () => {
    if (controller) return;
    resolve(new Response(new ReadableStream({ start: (it) => { controller = it; } })));
    init.signal.addEventListener("abort", () => { try { controller.error(new Error("aborted")); } catch {} });
  };
  for (const [second, chunk] of plan) setTimeout(() => {
    if (init.signal.aborted) return;
    open();
    controller.enqueue(new TextEncoder().encode(`data: ${JSON.stringify(chunk)}\n\n`));
    if (chunk.candidates[0].finishReason) controller.close();
  }, second * 1000);
});
const thought = { candidates: [{ content: { parts: [{ text: "hmm", thought: true }] } }] };
const silent = timed();
const names = (calls) => calls.map(({ url }) => /models\/([^:]+)/.exec(url)[1]);
const said = (told) => told.filter(({ type }) => type !== "start" && type !== "status");
let clock = Date.now() + 90 * 86_400_000;
const ownClock = () => {
  mock.timers.reset();
  mock.timers.enable({ apis: ["Date", "setTimeout", "setInterval"], now: (clock += 86_400_000) });
};

test("leaves a model that is thinking out loud to finish", async () => {
  ownClock();
  const plan = Array.from({ length: 30 }, (_, i) => [i * 5 + 1, thought]);
  const calls = gemini(timed(...plan, [152, says("Done.", "STOP")]));
  const answer = post({ ...hello, think: true }).then(all);
  await begun(calls);
  await seconds(155);
  const told = await answer;
  assert.equal(calls.length, 1);
  assert.deepEqual(said(told), [{ type: "text", text: "Done." }, { type: "done" }]);
  // Two and a half minutes, with a sign of life every five seconds.
  assert.ok(told.filter(({ type }) => type === "status").length >= 29);
});

test("asks a second model when the first says nothing, and stops the slower one", async () => {
  ownClock();
  const calls = gemini(silent, timed([3, says("Quick", "STOP")]));
  const answer = post({ ...hello, think: true }).then(all);
  await begun(calls);
  await seconds(7);
  assert.equal(calls.length, 1);
  await seconds(6);
  assert.deepEqual(said(await answer), [{ type: "text", text: "Quick" }, { type: "done" }]);
  assert.deepEqual(names(calls), ["gemini-3.6-flash", "gemini-3.8-flash"]);
  assert.deepEqual(calls.map(({ signal }) => signal.aborted), [true, true]);

  // The one that said nothing isn't asked first straight afterwards.
  const next = gemini(timed([1, says("ok", "STOP")]));
  const again = post({ ...hello, think: true }).then(all);
  await begun(next);
  await seconds(3);
  await again;
  assert.deepEqual(names(next), ["gemini-3.8-flash"]);
});

test("a slow first model still wins if it answers first, and answers are never mixed", async () => {
  ownClock();
  const calls = gemini(
    timed([10, says("One ")], [14, says("two ")], [16, says("three", "STOP")]),
    timed([4, says("Uno ")], [5, says("dos", "STOP")]),
  );
  const answer = post(hello).then(all);
  await begun(calls);
  await seconds(20);
  assert.equal(said(await answer).filter(({ type }) => type === "text").map(({ text }) => text).join(""), "One two three");
  assert.equal(calls.length, 2);
});

test("says it's slow when every model stays silent, and lets them all go", async () => {
  ownClock();
  const calls = gemini(silent);
  const answer = post(hello).then(all);
  await begun(calls);
  await seconds(77);
  assert.deepEqual(said(await answer), [{ type: "error", code: "slow" }]);
  assert.equal(calls.length, 4);
  assert.ok(calls.every(({ signal }) => signal.aborted));
});

test("a reply that starts just before the deadline is still finished", async () => {
  ownClock();
  // The deadline is 75 seconds.
  const calls = gemini(timed([15, thought], [30, thought], [45, thought], [60, thought], [72, says("The answer")], [78, says(" is 42.", "STOP")]), silent);
  const answer = post(hello).then(all);
  await begun(calls);
  await seconds(81);
  assert.deepEqual(said(await answer), [{ type: "text", text: "The answer" }, { type: "text", text: " is 42." }, { type: "done" }]);
});

test("an answer that stops arriving is cut off, not left hanging", async () => {
  ownClock();
  const calls = gemini(timed([1, says("Half")]));
  const answer = post(hello).then(all);
  await begun(calls);
  await seconds(50);
  assert.deepEqual(said(await answer), [{ type: "text", text: "Half" }, { type: "error", code: "cut" }]);
});

test("Stop reaches every model that was asked", async () => {
  ownClock();
  const calls = gemini(silent);
  const reader = (await post(hello)).body.getReader();
  await reader.read();
  await begun(calls);
  await seconds(10);
  assert.equal(calls.length, 2);
  await reader.cancel();
  assert.ok(calls.every(({ signal }) => signal.aborted));
  await seconds(20);
  assert.equal(calls.length, 2);
});

const working = (code) => ({ candidates: [{ content: { parts: [code ? { executableCode: { code: "1" } } : { codeExecutionResult: { output: "1" } }] } }] });

test("a model that is calculating isn't overtaken, and that shows even after its first words", async () => {
  ownClock();
  const calls = gemini(timed([1, thought], [2, says("Let me work it out.")], [3, working(true)], [27, working()], [28, says(" 42", "STOP")]), timed([1, says("a guess", "STOP")]));
  const answer = post({ ...hello, think: true }).then(all);
  await begun(calls);
  await seconds(30);
  const told = await answer;
  assert.equal(calls.length, 1);
  assert.equal(said(told).at(-2).text, " 42");
  assert.ok(told.filter(({ state }) => state === "calculating").length >= 4);

  ownClock();
  const quiet = gemini(timed([1, working(true)], [31, working()], [44, says("exact", "STOP")]), timed([1, says("a guess", "STOP")]));
  const second = post({ ...hello, think: true }).then(all);
  await begun(quiet);
  await seconds(46);
  assert.equal(said(await second)[0].text, "exact");
  assert.equal(quiet.length, 1);
});

test("doesn't wait minutes when nobody is left to ask", async () => {
  ownClock();
  const calls = gemini(silent, () => new Response("PerDay", { status: 429 }));
  const answer = post({ ...hello, think: true }).then(all);
  await begun(calls);
  await seconds(80);
  assert.deepEqual(said(await answer), [{ type: "error", code: "slow" }]);
  // The last one is the light model that hadn't been asked yet.
  assert.equal(calls.length, 5);
});

test("one model refusing doesn't stop another that is thinking", async () => {
  ownClock();
  const refuses = timed([1, { candidates: [{ finishReason: "RECITATION" }] }]);
  const calls = gemini(timed([8.5, thought], [13, says("The answer", "STOP")]), refuses);
  const answer = post(hello).then(all);
  await begun(calls);
  await seconds(15);
  assert.equal(said(await answer)[0].text, "The answer");

  ownClock();
  const none = gemini(silent, refuses);
  const refused = post(hello).then(all);
  await begun(none);
  await seconds(11);
  assert.deepEqual(said(await refused), [{ type: "error", code: "blocked" }]);
});

test("a model that stalls half way is backed up, and the lightest gets a second try", async () => {
  ownClock();
  // The real case: the strong models are out of quota, and the light one goes quiet after calculating.
  const spent = () => new Response("PerDay", { status: 429 });
  const calls = gemini(spent, spent, timed([2, thought], [3, working(true)], [4, working()]), silent, timed([5, says("518", "STOP")]));
  const answer = post({ ...hello, think: true }).then(all);
  await begun(calls);
  await seconds(35);
  assert.deepEqual(said(await answer), [{ type: "text", text: "518" }, { type: "done" }]);
  assert.deepEqual(names(calls), ["gemini-3.6-flash", "gemini-3.8-flash", "gemini-3.5-flash-lite", "gemini-helium", "gemini-3.5-flash-lite"]);

  // One that has just refused isn't asked again.
  ownClock();
  const none = gemini(spent);
  assert.deepEqual(said(await post({ ...hello, think: true }).then(all)), [{ type: "error", code: "quota" }]);
  // Four that think, and the light one that hadn't been asked.
  assert.equal(none.length, 5);
});

/** Stands in for Gemini and the search services together. */
function online({ answers, tavily, wikipedia }) {
  const asked = [], searches = [];
  globalThis.fetch = async (url, init = {}) => {
    const { hostname } = new URL(url);
    if (hostname === "api.tavily.com") {
      searches.push({ hostname, key: init.headers.Authorization, ...JSON.parse(init.body) });
      return tavily();
    }
    if (hostname.endsWith("wikipedia.org")) {
      searches.push({ hostname, query: new URL(url).searchParams.get("gsrsearch") });
      return wikipedia();
    }
    asked.push(JSON.parse(new TextDecoder().decode(init.body)));
    return answers[Math.min(asked.length, answers.length) - 1]();
  };
  return { asked, searches };
}
const wants = (query, more = {}) => () => sse({ candidates: [{
  content: { parts: [{ text: "hm", thought: true }, { functionCall: { id: "c1", name: "search_web", args: { query, ...more } }, thoughtSignature: "sig" }] }, finishReason: "STOP",
}] });
const page = { title: "Jane Doe", url: "https://example.com/jane", content: "Jane Doe is a chemist." };

test("searches the web, gives the model what it found, and says so meanwhile", async () => {
  const { asked, searches } = online({
    answers: [wants("Jane Doe chemist"), () => sse(says("A chemist [1].", "STOP"))],
    tavily: () => Response.json({ results: [page, { title: "Odd", url: "javascript:alert(1)", content: "x" }] }),
  });
  const told = await all(await post({ messages: [{ role: "user", text: "Who is Jane Doe?" }] }, { env: { TAVILY_API_KEY: "tvly" } }));
  assert.ok(told.some((event) => event.state === "searching"));
  assert.equal(told.at(-1).searches.length, 1);
  delete told.at(-1).searches;
  assert.deepEqual(told.slice(-2), [{ type: "text", text: `A chemist [${new URL(page.url).hostname}](${page.url}).` }, { type: "done" }]);
  assert.equal(searches.length, 1);
  assert.deepEqual([searches[0].key, searches[0].query, searches[0].topic], ["Bearer tvly", "Jane Doe chemist", "general"]);
  const [question, call, result] = asked[1].contents;
  assert.equal(question.role, "user");
  // Exactly as it came, signature and all.
  assert.deepEqual(call.parts[1], { functionCall: { id: "c1", name: "search_web", args: { query: "Jane Doe chemist" } }, thoughtSignature: "sig" });
  const { id, name, response } = result.parts[0].functionResponse;
  assert.deepEqual([id, name], ["c1", "search_web"]);
  assert.deepEqual(response.results, [{ source: 1, site: new URL(page.url).hostname, title: page.title, text: page.content }]);
  assert.match(response.how_to_cite, /square brackets/);
});

test("falls back to Wikipedia, in Arabic too, and still answers when nothing is found", async () => {
  const wikipedia = () => Response.json({ query: { pages: [{ index: 1, title: "الكويت", fullurl: "https://ar.wikipedia.org/wiki/x", extract: "دولة" }] } });
  let { asked, searches } = online({ answers: [wants("الكويت"), () => sse(says("ok", "STOP"))], tavily: () => new Response("out of credits", { status: 432 }), wikipedia });
  await events(await post(hello, { env: { TAVILY_API_KEY: "tvly" } }));
  assert.deepEqual(searches.map(({ hostname }) => hostname), ["api.tavily.com", "ar.wikipedia.org"]);
  assert.equal(asked[1].contents.at(-1).parts[0].functionResponse.response.results[0].text, "دولة");
  ({ asked, searches } = online({ answers: [wants("nobody"), () => sse(says("Not found", "STOP"))], wikipedia: () => new Response("no", { status: 429 }) }));
  assert.deepEqual(await events(await post(hello)), [{ type: "text", text: "Not found" }, { type: "done" }]);
  assert.equal(searches[0].hostname, "en.wikipedia.org");
  assert.deepEqual(asked[1].contents.at(-1).parts[0].functionResponse.response.results, []);
});

test("a model that keeps searching is told to answer", async () => {
  const { asked, searches } = online({
    answers: [wants("a"), wants("b"), wants("A "), () => sse(says("Enough", "STOP"))],
    tavily: () => Response.json({ results: [page] }),
  });
  assert.deepEqual(await events(await post(hello, { env: { TAVILY_API_KEY: "tvly" } })), [
    { type: "text", text: "Enough" },
    // Nothing was linked, so it says where to read more.
    { type: "text", text: `\n\nPages about this: [${new URL(page.url).hostname}](${page.url})` },
    { type: "done" },
  ]);
  assert.equal(searches.length, 2, "The same search is only paid for once");
  assert.deepEqual(asked.map((body) => body.tool_config.function_calling_config?.mode), [undefined, undefined, undefined, "NONE"]);
  assert.equal(asked[3].contents.length, 7);
});

test("answers without searching if Gemini won't take the tool", async () => {
  const { asked } = online({ answers: [() => new Response("no tools", { status: 400 }), () => sse(says("ok", "STOP"))] });
  assert.deepEqual(await events(await post(hello)), [{ type: "text", text: "ok" }, { type: "done" }]);
  assert.equal(asked[1].tools, undefined);
  assert.match(asked[1].system_instruction.parts[0].text, /can't browse the web/);
});

test("source numbers become links, however the answer is cut up", async () => {
  const pages = [
    { title: "A", url: "https://www.bbc.com/a", content: "a" },
    { title: "B", url: "https://en.wikipedia.org/wiki/B_(letter)", content: "b" },
  ];
  const a = "[bbc.com](https://www.bbc.com/a)", b = "[Wikipedia](https://en.wikipedia.org/wiki/B_%28letter%29)";
  const cases = [
    ["One[1]. Two [2].", `One ${a}. Two ${b}.`],
    ["Both [1][2], or [1, 2]\nand again [1, 2]", `Both ${a} ${b}, or\nand again ${a} ${b}`],
    ["واحد【1】.", `واحد ${a}.`],
    ["Since [2019], from [0, 1], not [9] [1]", `Since [2019], from [0, 1], not ${a}`],
    ["Use `list[1]` or\n```\nx[2]\n```\nas shown [1]", `Use \`list[1]\` or\n\`\`\`\nx[2]\n\`\`\`\nas shown ${a}`],
    ["See [1](https://x.y) and [this](https://x.y)", "See [1](https://x.y) and [this](https://x.y)"],
    ["Plain", `Plain\n\nPages about this: ${a} · ${b}`],
  ];
  for (const [written, wanted] of cases) {
    for (const size of [1, 2, 3, 5, 100]) {
      const pieces = written.match(new RegExp(`[^]{1,${size}}`, "g"));
      online({ answers: [wants("x"), () => sse(...pieces.map((piece) => says(piece)), says("", "STOP"))], tavily: () => Response.json({ results: pages }) });
      const told = await events(await post(hello, { env: { TAVILY_API_KEY: "tvly" } }));
      assert.equal(told.filter((event) => event.type === "text").map((event) => event.text).join(""), wanted, `${written} in pieces of ${size}`);
    }
  }
});

test("news means the last month, even when the model writes it as words", async () => {
  const { searches } = online({ answers: [wants("Kuwait", { news: "true" }), () => sse(says("ok", "STOP"))], tavily: () => Response.json({ results: [] }), wikipedia: () => Response.json({}) });
  await events(await post(hello, { env: { TAVILY_API_KEY: "tvly" } }));
  assert.deepEqual([searches[0].topic, searches[0].time_range], ["news", "month"]);
});

test("searches whatever names the model gives the words, and for the question itself without any", async () => {
  const call = (args) => () => sse({ candidates: [{ content: { parts: [{ functionCall: { name: "search_web", args } }] }, finishReason: "STOP" }] });
  for (const [args, wanted] of [
    [{ queries: ["KWD to USD", "dinar rate"] }, "KWD to USD"],
    [{ q: "KWD to USD", news: "true" }, "KWD to USD"],
    [{ query: ["KWD to USD"] }, "KWD to USD"],
    [{ query: "  ", news: true }, "hello there"],
    [{}, "hello there"],
    [undefined, "hello there"],
  ]) {
    const { searches } = online({ answers: [call(args), () => sse(says("3.2 [1]", "STOP"))], tavily: () => Response.json({ results: [page] }) });
    const told = await all(await post({ messages: [{ role: "user", text: "hello there" }] }, { env: { TAVILY_API_KEY: "tvly" } }));
    assert.equal(searches[0]?.query, wanted, JSON.stringify(args));
    const [search] = told.at(-1).searches;
    assert.deepEqual([search.asked, search.found], [Object.keys(args ?? {}).join(), 1]);
  }
});

test("news that finds nothing becomes an ordinary search", async () => {
  let count = 0;
  const { searches } = online({ answers: [wants("Kuwait", { news: true }), () => sse(says("ok [1]", "STOP"))], tavily: () => Response.json({ results: count++ ? [page] : [] }) });
  await events(await post(hello, { env: { TAVILY_API_KEY: "tvly" } }));
  assert.deepEqual(searches.map(({ topic }) => topic), ["news", "general"]);
});

test("a second model starts with what the first one found", async () => {
  const { asked, searches } = online({
    answers: [wants("Jane Doe"), () => new Response("busy", { status: 503 }), () => sse(says("A chemist [1].", "STOP"))],
    tavily: () => Response.json({ results: [page] }),
  });
  const told = await events(await post(hello, { env: { TAVILY_API_KEY: "tvly" } }));
  assert.equal(told[0].text, `A chemist [example.com](${page.url}).`);
  assert.equal(searches.length, 1);
  assert.equal(asked[2].contents.length, 1);
  assert.match(asked[2].contents[0].parts.at(-1).text, /already found[^]*Jane Doe is a chemist/);
  assert.equal(asked[0].contents[0].parts.length, asked[2].contents[0].parts.length - 1);
});

test("says why a search failed, without saying what was searched for", async () => {
  online({ answers: [wants("secret words"), () => sse(says("Nothing", "STOP"))], tavily: () => new Response("secret words", { status: 429 }), wikipedia: () => new Response("no", { status: 403 }) });
  const { searches } = (await all(await post(hello, { env: { TAVILY_API_KEY: "tvly" } }))).at(-1);
  assert.equal(searches[0].trouble, "tavily 429,wikipedia 403");
  assert.doesNotMatch(JSON.stringify(searches), /secret/);
});

const thinksLonger = ({ body }) => body.generationConfig.thinkingConfig.thinkingLevel === "high";

test("when all the models have gone quiet, one answers quickly from what was found", async () => {
  ownClock();
  const quick = timed([1, says("779 USD [1]", "STOP")]);
  const asked = [];
  globalThis.fetch = async (url, init) => {
    if (new URL(url).hostname === "api.tavily.com") return Response.json({ results: [page] });
    const call = { url: String(url), body: JSON.parse(new TextDecoder().decode(init.body)), signal: init.signal };
    asked.push(call);
    if (asked.length === 1) return wants("KWD to USD")();
    return (thinksLonger(call) ? silent : quick)(init);
  };
  const answer = post({ messages: [{ role: "user", text: "250 KWD?" }], think: true }, { env: { TAVILY_API_KEY: "tvly" } }).then(all);
  await begun(asked);
  await seconds(100);
  assert.equal((await answer).filter(({ type }) => type === "text").map(({ text }) => text).join(""), `779 USD [example.com](${page.url})`);
  const last = asked.at(-1);
  assert.equal(names([last])[0], "gemini-3.5-flash-lite");
  assert.equal(asked.filter((call) => !thinksLonger(call)).length, 1);
  assert.match(JSON.stringify(last.body.contents), /already found/);
  assert.ok(!last.body.tools.some((tool) => tool.code_execution));
});

test("when all the models were busy, a light one is tried once more", async () => {
  const calls = gemini(...Array.from({ length: 4 }, () => () => new Response("busy", { status: 503 })), () => sse(says("ok", "STOP")));
  assert.deepEqual(said(await post({ ...hello, think: true }).then(all)), [{ type: "text", text: "ok" }, { type: "done" }]);
  assert.equal(thinksLonger(calls.at(-1)), false);
  // And it doesn't go on forever.
  const none = gemini(() => new Response("bad", { status: 400 }));
  assert.equal(said(await post({ ...hello, think: true }).then(all))[0].type, "error");
  assert.ok(none.length < 14, String(none.length));
});

test("the last resort waits for one that is still thinking", async () => {
  ownClock();
  const spent = () => new Response("PerDay", { status: 429 });
  const calls = gemini(timed([10, thought], [25, thought], [40, thought], [55, says("exact", "STOP")]), spent);
  const answer = post({ ...hello, think: true }).then(all);
  await begun(calls);
  await seconds(60);
  assert.equal(said(await answer)[0].text, "exact");
  assert.ok(calls.every(thinksLonger));
});
