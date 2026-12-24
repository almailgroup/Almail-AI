import { expect, type Page, type Route, test as base } from "@playwright/test";

export { expect };
export type { Page };

/** Tests never touch the real Worker. By default it answers as if our code isn't installed. */
export const test = base.extend<{ worker: { answer: (route: Route) => unknown } }>({
  worker: [
    async ({ context, page }, use) => {
      const worker: { answer: (route: Route) => unknown } = { answer: (route) => route.fulfill({ json: {} }) };
      await context.route("https://*.workers.dev/**", (route) => worker.answer(route));
      const errors: string[] = [];
      page.on("pageerror", (error) => errors.push(error.message));
      page.on("console", (message) => message.type() === "error" && errors.push(message.text()));
      await use(worker);
      // The browser logs every refused request itself, which some tests cause on purpose.
      expect(errors.filter((error) => !error.startsWith("Failed to load resource"))).toEqual([]);
    },
    { auto: true },
  ],
});

/** Answers messages as the installed Worker would. */
export function live(reply: (body: any) => object[]) {
  return (route: Route) => {
    if (route.request().method() === "GET") return route.fulfill({ json: { name: "almail-ai", ready: true } });
    const events = reply(route.request().postDataJSON());
    return route.fulfill({ contentType: "application/x-ndjson", body: events.map((event) => `${JSON.stringify(event)}\n`).join("") });
  };
}
/** Answers piece by piece, as the page is told with window.feed(…). Requests are kept in window.asked. */
export const fed = () => {
  const real = window.fetch;
  const w = window as any;
  w.asked = [];
  window.fetch = async (url, init) => {
    if (!String(url).includes("workers.dev")) return real(url, init);
    if (init?.method !== "POST") return Response.json({ name: "almail-ai", ready: true, version: 2 });
    w.asked.push({ ...JSON.parse(String(init.body)), visitor: (init.headers as any)["X-Visitor"] });
    const encoder = new TextEncoder();
    return new Response(
      new ReadableStream({
        start(controller) {
          init.signal?.addEventListener("abort", () => controller.error(new DOMException("Stopped", "AbortError")));
          w.feed = (...events: object[]) => events.forEach((event) => controller.enqueue(encoder.encode(`${JSON.stringify(event)}\n`)));
        },
      }),
    );
  };
};
export async function feed(page: Page, ...events: object[]) {
  await page.waitForFunction(() => (window as any).feed);
  await page.evaluate((events) => (window as any).feed(...events), events);
}
export const words = (text: string) => ({ type: "text", text });
export const done = { type: "done" };

/** A PDF that looks whole, of any size. */
export const pdf = (size = 100) => {
  const end = "\nstartxref\n9\n%%EOF";
  return Buffer.concat([Buffer.from("%PDF-1.4\n"), Buffer.alloc(Math.max(0, size - 9 - end.length)), Buffer.from(end)]);
};

export const say = (text: string) => [{ type: "text", text }, { type: "done" }];

export const box = (page: Page) => page.getByRole("textbox", { name: "Message", exact: true });
export const bubbles = (page: Page) => page.locator(".bubble");
export const replies = (page: Page) => page.getByRole("article", { name: "Almail AI" });
export const phone = () => test.info().project.name === "phone";

export async function send(page: Page, text: string) {
  await box(page).fill(text);
  await page.getByRole("button", { name: "Send message" }).click();
}

export async function finished(page: Page) {
  await expect(page.getByRole("button", { name: "Send message" })).toBeVisible({ timeout: 10_000 });
}

export async function ask(page: Page, text: string) {
  await send(page, text);
  await finished(page);
}

export async function openSidebar(page: Page) {
  if (phone()) await page.getByRole("button", { name: "Open sidebar" }).click();
}

export async function openSettings(page: Page) {
  await openSidebar(page);
  await page.getByRole("button", { name: "Settings" }).click();
}

export async function openChatMenu(page: Page, title: string, item: string) {
  await openSidebar(page);
  await page.getByRole("button", { name: `Options for ${title}` }).click();
  await page.getByRole("menuitem", { name: item, exact: true }).click();
}

export async function edit(page: Page, index: number, text: string) {
  await page.locator(".user").nth(index).hover();
  await page.getByRole("button", { name: "Edit message" }).nth(index).click();
  await page.getByRole("textbox", { name: "Edit message" }).fill(text);
  await page.getByRole("button", { name: "Send", exact: true }).click();
  await finished(page);
}

/** Drops or pastes, with whatever the clipboard or pointer was carrying. */
export function transfer(page: Page, selector: string, type: "drop" | "paste", files: { name: string; type: string; body: string }[], text = "") {
  return page.evaluate(
    ({ selector, type, files, text }) => {
      const data = new DataTransfer();
      for (const { name, type, body } of files) data.items.add(new File([body], name, { type }));
      if (text) data.setData("text/plain", text);
      const init = { bubbles: true, cancelable: true };
      const event = type === "drop" ? new DragEvent("drop", { ...init, dataTransfer: data }) : new ClipboardEvent("paste", { ...init, clipboardData: data });
      document.querySelector(selector)!.dispatchEvent(event);
      return event.defaultPrevented;
    },
    { selector, type, files, text },
  );
}

/** Stands in for the browser's voice typing. Say words with window.heard("…"). */
export const fakeVoice = () => {
  class Fake {
    lang = "";
    onresult: any;
    onend: any;
    start() {
      (window as any).listening = this.lang;
      (window as any).heard = (transcript: string) => this.onresult({ results: [[{ transcript }]] });
    }
    stop() {
      setTimeout(() => this.onend());
    }
    abort() {
      setTimeout(() => this.onend());
    }
  }
  (window as any).SpeechRecognition = (window as any).webkitSpeechRecognition = Fake;
};
