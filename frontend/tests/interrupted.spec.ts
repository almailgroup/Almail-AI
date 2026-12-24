import { box, bubbles, done, expect, fed, feed, finished, openSidebar, type Page, replies, send, test, words } from "./helpers";

const LONG = Array.from({ length: 60 }, (_, index) => `Sentence number ${index} is here.`).join(" ");
const kept = (page: Page) => page.evaluate(() => Object.keys(localStorage).filter((name) => name.startsWith("almail:reply:")));
const asked = (page: Page) => page.evaluate(() => (window as any).asked);
const progress = { type: "status", state: "thinking" };

test.beforeEach(async ({ page, context }) => {
  await context.addInitScript(fed);
  await page.goto("/");
  await expect(box(page)).toBeVisible();
});

/** Reloads while a reply is half written. */
async function interrupt(page: Page, text: string) {
  await send(page, "Write a lot");
  await feed(page, words(text));
  await expect(replies(page)).toContainText(text.slice(0, 20));
  await page.reload();
  await expect(page.getByText("This reply was interrupted.")).toBeVisible();
}

test("a reload keeps everything that had arrived, and Continue finishes it in place", async ({ page }) => {
  await interrupt(page, `${LONG} It ends with half a wo`);
  await expect(replies(page)).toContainText(`${LONG} It ends with half a wo`);
  await page.reload();
  await expect(replies(page)).toContainText("half a wo");

  await page.getByRole("button", { name: "Continue" }).click();
  await expect(page.getByText("Thinking")).toBeVisible();
  await expect(replies(page)).toContainText("half a wo");
  await feed(page, words("word and carries on from there."), done);
  await finished(page);
  await expect(replies(page)).toHaveCount(1);
  await expect(replies(page)).toContainText(`${LONG} It ends with half a word and carries on from there.`);
  await expect(page.getByText("This reply was interrupted.")).toHaveCount(0);
  const [{ messages, visitor }] = await asked(page);
  expect(messages.map((message: any) => message.role)).toEqual(["user", "assistant", "user"]);
  expect(visitor).toMatch(/^[\w-]{36}$/);
  await page.reload();
  await expect(replies(page)).toContainText("half a word and carries on from there.");
  await expect(bubbles(page)).toHaveCount(1);
  expect(await kept(page)).toEqual([]);
});

test("Continue leaves out words that are said again, and keeps the text if it fails", async ({ page }) => {
  await interrupt(page, "The sky is blue. Light bends as it goes through the air");
  await page.getByRole("button", { name: "Continue" }).click();
  await feed(page, { type: "error", code: "busy" });
  await expect(page.getByRole("alert")).toContainText("very busy");
  await expect(replies(page)).toContainText("goes through the air");
  await page.evaluate(() => delete (window as any).feed);
  await page.getByRole("button", { name: "Continue" }).click();
  await feed(page, words("Light bends as it goes through the "), words("air, and blue bends most."), done);
  await finished(page);
  await expect(replies(page).locator(".markdown")).toHaveText("The sky is blue. Light bends as it goes through the air, and blue bends most.");
});

test("a reload before the first word offers another try, and leaves no empty version", async ({ page }) => {
  await send(page, "Hello");
  await feed(page, progress);
  await page.reload();
  await page.getByRole("button", { name: "Try again" }).click();
  await feed(page, words("Here you go."), done);
  await finished(page);
  await expect(replies(page)).toContainText("Here you go.");
  await expect(page.getByRole("group", { name: /Version/ })).toHaveCount(0);
});

test("stopping or finishing just before a reload isn't an interruption", async ({ page }) => {
  await send(page, "One");
  await feed(page, words("Some words here."));
  await expect(replies(page)).toContainText("Some words");
  await page.evaluate(() => {
    (document.querySelector('[aria-label="Stop reply"]') as HTMLElement).click();
    return new Promise((resolve) => setTimeout(resolve, 5));
  });
  await page.reload();
  await expect(page.getByText("This reply was stopped.")).toBeVisible();
  await expect(replies(page)).toContainText("Some words here.");
});

test("a temporary chat is never kept, even while it's being written", async ({ page }) => {
  await page.getByRole("button", { name: "Temporary chat" }).click();
  await send(page, "Secret");
  await feed(page, words("A secret answer"));
  await expect(replies(page)).toContainText("A secret answer");
  await page.waitForTimeout(300);
  expect(await kept(page)).toEqual([]);
});

test("another tab waits for the reply, and takes over if its page closes", async ({ page, context }) => {
  await send(page, "Hello");
  await feed(page, words("The first half of it"));
  await expect(replies(page)).toContainText("first half");
  const other = await context.newPage();
  await other.goto(page.url());
  await expect(other.getByText("Being answered in another tab.")).toBeVisible();
  await page.close();
  await expect(other.getByText("This reply was interrupted.")).toBeVisible();
  await expect(replies(other)).toContainText("The first half of it");

  const third = await context.newPage();
  await third.goto(other.url());
  await expect(third.getByRole("button", { name: "Continue" })).toBeVisible();
  await Promise.all([other, third].map((tab) => tab.getByRole("button", { name: "Continue" }).click({ timeout: 2000 }).catch(() => {})));
  await expect.poll(async () => (await Promise.all([other, third].map(asked))).flat().length).toBe(1);
  await other.waitForTimeout(300);
  expect((await Promise.all([other, third].map(asked))).flat()).toHaveLength(1);
});

test("a deleted chat doesn't come back from a reply that was being kept", async ({ page }) => {
  await send(page, "Delete me");
  await feed(page, words("Some words that were kept"));
  await expect(replies(page)).toContainText("Some words");
  await openSidebar(page);
  await page.getByRole("button", { name: "Options for Delete me" }).click();
  await page.getByRole("menuitem", { name: "Delete" }).click();
  await page.reload();
  await expect(box(page)).toBeVisible();
  await openSidebar(page);
  await expect(page.locator(".chat-link")).toHaveCount(0);
  expect(await kept(page)).toEqual([]);
});

test("a long wait shows what's happening and counts", async ({ page }) => {
  await page.clock.install();
  await page.reload();
  await expect(box(page)).toBeVisible();
  await page.getByRole("button", { name: "Add files and tools" }).click();
  await page.getByRole("menuitemcheckbox", { name: "Think longer" }).click();
  await send(page, "Count something");
  await feed(page, { type: "start", left: 59 }, progress);
  await expect(page.getByText("Thinking longer")).toBeVisible();
  await page.clock.fastForward(25_000);
  await expect(page.locator(".waiting")).toContainText("25 seconds");
  await feed(page, { type: "status", state: "calculating" });
  await expect(page.locator(".waiting")).toContainText("Calculating");
  await feed(page, words("Done"), done);
  await finished(page);
  await expect(page.locator(".waiting")).toHaveCount(0);
});

test("a short ending counts, even if the same characters came before", async ({ page }) => {
  await interrupt(page, "You have 42 apples and gave none away. So the answer is:");
  await page.getByRole("button", { name: "Continue" }).click();
  await feed(page, words("42"), done);
  await finished(page);
  await expect(replies(page).locator(".markdown")).toHaveText("You have 42 apples and gave none away. So the answer is: 42");
});

test("words that arrive just before a pause are shown", async ({ page }) => {
  await send(page, "Add them up");
  await feed(page, words("Let me work it out."), words(" First I add"), words(" the two totals."), { type: "status", state: "calculating" });
  await expect(replies(page)).toContainText("First I add the two totals.");
  await expect(page.locator(".waiting")).toContainText("Calculating");
});

test("Undo in another tab brings back what had arrived", async ({ page, context }) => {
  await send(page, "Tell me a story");
  await feed(page, words("Sentence one. Sentence two."));
  await expect(replies(page)).toContainText("Sentence two.");
  const other = await context.newPage();
  const address = page.url();
  await other.goto(address);
  await expect(other.getByText("Being answered in another tab.")).toBeVisible();
  await openSidebar(other);
  await other.getByRole("button", { name: "Options for Tell me a story" }).click();
  await other.getByRole("menuitem", { name: "Delete" }).click();
  await other.getByRole("button", { name: "Undo" }).click();
  await other.waitForTimeout(300);
  await other.goto(address);
  await other.reload();
  await expect(replies(other)).toContainText("Sentence one. Sentence two.");
  await expect(other.getByRole("button", { name: "Continue" })).toBeVisible();
});
