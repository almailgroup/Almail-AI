import { ask, box, expect, finished, openChatMenu, openSettings, openSidebar, type Page, phone, replies, send, test } from "./helpers";

test.beforeEach(async ({ page }) => {
  await page.goto("/");
  await expect(box(page)).toBeVisible();
});

test("sends a message, streams a reply and keeps both after a reload", async ({ page }) => {
  await box(page).fill("Hello there");
  await box(page).press("Enter");
  await expect(page.getByText("Thinking")).toBeVisible();
  await finished(page);
  await expect(replies(page)).toContainText("not connected to an AI model yet");
  await page.reload();
  await expect(page.locator(".bubble")).toHaveText("Hello there");
  await expect(replies(page)).toContainText("not connected to an AI model yet");
});

test("Shift+Enter adds a line and an empty message can't be sent", async ({ page }) => {
  await expect(page.getByRole("button", { name: "Send message" })).toBeDisabled();
  await box(page).fill("one");
  await box(page).press("Shift+Enter");
  await box(page).pressSequentially("two");
  await expect(box(page)).toHaveValue("one\ntwo");
});

test("stops a reply and tries again", async ({ page }) => {
  await send(page, "Hello");
  await expect(replies(page)).toContainText("I'm not");
  await page.getByRole("button", { name: "Stop reply" }).click();
  await expect(page.getByText("This reply was stopped.")).toBeVisible();
  await page.getByRole("button", { name: "Try again" }).click();
  await finished(page);
  await expect(replies(page)).toHaveCount(1);
  await expect(replies(page)).toContainText("some math");
  await expect(page.getByText("This reply was stopped.")).toHaveCount(0);
});

test("code is highlighted and copies exactly", async ({ page }) => {
  await send(page, "Show me some code");
  await finished(page);
  await expect(page.locator(".code .hljs-keyword").first()).toBeVisible();
  await page.locator(".code").getByRole("button", { name: "Copy" }).click();
  const copied = await page.evaluate(() => navigator.clipboard.readText());
  expect(copied).toBe(
    'def greet(name: str) -> str:\n    """Return a friendly greeting."""\n    return f"Hello, {name}!"\n\nprint(greet("Almail"))',
  );
});

test("math is drawn, not shown as source", async ({ page }) => {
  await send(page, "Show me math");
  await finished(page);
  await expect(page.locator("math")).toHaveCount(2);
  await expect(page.locator("math mfrac")).toHaveCount(1);
});

test("attaches files and refuses ones it can't use", async ({ page }) => {
  const picker = page.locator('input[type="file"]');
  await picker.setInputFiles([
    { name: "notes.md", mimeType: "text/markdown", buffer: Buffer.from("# Notes") },
    { name: "app.zip", mimeType: "application/zip", buffer: Buffer.from("zip") },
  ]);
  await expect(page.getByText("app.zip can't be attached")).toBeVisible();
  await picker.setInputFiles("public/assets/icon-192.png");
  await expect(page.getByRole("button", { name: "Open icon-192.png" })).toBeVisible();
  await page.getByRole("button", { name: "Remove icon-192.png" }).click();
  await expect(page.getByRole("button", { name: "Open icon-192.png" })).toHaveCount(0);
  // A file on its own is enough to send.
  await page.getByRole("button", { name: "Send message" }).click();
  await finished(page);
  await expect(replies(page)).toContainText("notes.md");
});

test("thinking longer switches on, shows by name and goes with the message", async ({ page }) => {
  await page.getByRole("button", { name: "Add files and tools" }).click();
  await page.getByRole("menuitemcheckbox", { name: "Think longer" }).click();
  await expect(page.locator(".chip").getByText("Think longer")).toBeVisible();
  await ask(page, "Why?");
  await expect(page.locator(".user").getByText("Think longer")).toBeVisible();
  await expect(page.getByRole("button", { name: "Turn off Think longer" })).toHaveCount(0);
});

test("renames, pins, searches, downloads and deletes a chat", async ({ page }) => {
  await send(page, "Apples");
  await finished(page);
  await openChatMenu(page, "Apples", "Rename");
  await page.getByRole("textbox", { name: "Chat name" }).fill("Fruit");
  await page.getByRole("textbox", { name: "Chat name" }).press("Enter");
  await expect(page.locator(".chat-link", { hasText: "Fruit" })).toBeVisible();

  await page.getByRole("button", { name: "Options for Fruit" }).click();
  await page.getByRole("menuitem", { name: "Pin", exact: true }).click();
  await expect(page.getByRole("heading", { name: "Pinned" })).toBeVisible();

  const search = page.getByRole("textbox", { name: "Search chats" });
  await search.fill("zzz");
  await expect(page.getByText("No chats match your search.")).toBeVisible();
  await search.fill("apples"); // in the message, no longer in the title
  await expect(page.locator(".chat-link", { hasText: "Fruit" })).toBeVisible();

  const download = page.waitForEvent("download");
  await page.getByRole("button", { name: "Options for Fruit" }).click();
  await page.getByRole("menuitem", { name: "Download" }).click();
  expect((await download).suggestedFilename()).toBe("Fruit.md");

  await page.getByRole("button", { name: "Options for Fruit" }).click();
  await page.getByRole("menuitem", { name: "Delete" }).click();
  await expect(page.locator(".chat-link", { hasText: "Fruit" })).toHaveCount(0);
  await page.getByRole("button", { name: "Undo" }).click();
  await expect(page.locator(".chat-link", { hasText: "Fruit" })).toBeVisible();
});

test("a reply keeps going while you're in another chat, and Back returns to it", async ({ page }) => {
  await send(page, "First");
  await expect(page.getByRole("button", { name: "Stop reply" })).toBeVisible();
  await openSidebar(page);
  await page.locator(".sidebar").getByRole("button", { name: "New chat" }).click();
  await expect(page.getByRole("heading", { name: "How can I help?" })).toBeVisible();
  await page.goBack();
  await finished(page);
  await expect(replies(page)).toContainText("some math");
});

test("settings: theme and instructions persist, deleting everything asks first", async ({ page }) => {
  await ask(page, "Hello");
  await openSettings(page);
  await page.getByText("Light", { exact: true }).click();
  await page.getByRole("textbox", { name: "Instructions" }).fill("Be brief");
  await page.reload();
  await expect(page.locator("html")).toHaveAttribute("data-theme", "light");
  await openSettings(page);
  await expect(page.getByRole("textbox", { name: "Instructions" })).toHaveValue("Be brief");
  await page.getByRole("button", { name: "Delete all", exact: true }).click();
  await expect(page.getByText("This can't be undone")).toBeVisible();
  await page.getByRole("button", { name: "Delete all", exact: true }).click();
  await expect(page.getByRole("heading", { name: "How can I help?" })).toBeVisible();
});

test("an unsent message stays with its chat", async ({ page }) => {
  await ask(page, "Hello");
  await box(page).fill("half written");
  await openSidebar(page);
  await page.locator(".sidebar").getByRole("button", { name: "New chat" }).click();
  await expect(box(page)).toHaveValue("");
  await openSidebar(page);
  await page.locator(".chat-link", { hasText: "Hello" }).click();
  await expect(box(page)).toHaveValue("half written");
});

test("shortcuts: search, new chat", async ({ page }) => {
  test.skip(phone(), "No keyboard on a phone");
  await page.getByRole("button", { name: "Close sidebar" }).click();
  await page.keyboard.press("Control+k");
  await expect(page.getByRole("textbox", { name: "Search chats" })).toBeFocused();
  await send(page, "Hello");
  await page.keyboard.press("Control+Shift+o");
  await expect(page.getByRole("heading", { name: "How can I help?" })).toBeVisible();
  await expect(box(page)).toBeFocused();
});

test("nothing spills off the side of the screen", async ({ page }) => {
  for (const text of ["Show me code", "Show me a table", "x".repeat(400)]) {
    await send(page, text);
    await finished(page);
  }
  const spill = await page.evaluate(() => {
    const scroller = document.querySelector(".scroller")!;
    return Math.max(document.documentElement.scrollWidth - innerWidth, scroller.scrollWidth - scroller.clientWidth);
  });
  expect(spill).toBeLessThanOrEqual(0);
});

test.describe("moving background", () => {
  const picture = (page: Page) => page.locator("canvas.background").screenshot();

  test("moves, can be changed or turned off, and remembers the choice", async ({ page }) => {
    await page.emulateMedia({ reducedMotion: "no-preference" });
    const first = await picture(page);
    await page.waitForTimeout(500);
    expect((await picture(page)).equals(first)).toBe(false);

    await openSettings(page);
    await page.getByText("Stars", { exact: true }).click();
    await page.reload();
    await openSettings(page);
    await expect(page.getByRole("radio", { name: "Stars" })).toBeChecked();
    await page.getByText("Off", { exact: true }).click();
    await expect(page.locator("canvas.background")).toHaveCount(0);
  });

  test("holds still for people who ask for less motion", async ({ page }) => {
    await expect(page.locator("canvas.background")).toBeVisible();
    const first = await picture(page);
    await page.waitForTimeout(500);
    expect((await picture(page)).equals(first)).toBe(true);
  });
});
