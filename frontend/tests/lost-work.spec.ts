import { ask, box, bubbles, edit, expect, fakeVoice, finished, live, openSettings, openSidebar, phone, replies, say, send, test, transfer } from "./helpers";

test.beforeEach(async ({ page }) => {
  await page.addInitScript(fakeVoice);
  await page.goto("/");
  await expect(box(page)).toBeVisible();
});

test("editing an old message keeps everything that came after it", async ({ page }) => {
  for (const text of ["One", "Two", "Three"]) await ask(page, text);
  await edit(page, 0, "Uno");
  await expect(bubbles(page)).toHaveText(["Uno"]);
  await expect(page.getByRole("group", { name: "Version 2 of 2" })).toBeVisible();
  await page.reload();
  await expect(bubbles(page)).toHaveText(["Uno"]);
  await page.getByRole("button", { name: "Previous version" }).click();
  await expect(bubbles(page)).toHaveText(["One", "Two", "Three"]);
  await page.reload();
  await expect(bubbles(page)).toHaveText(["One", "Two", "Three"]);
});

test("trying again keeps the first reply, and only sends what's showing", async ({ page, worker }) => {
  let count = 0;
  const asked: string[][] = [];
  worker.answer = live((body) => {
    asked.push(body.messages.map((message: any) => message.text));
    return say(`Answer ${++count}`);
  });
  await page.reload();
  await ask(page, "Q");
  await page.getByRole("button", { name: "Try again" }).click();
  await expect(replies(page)).toContainText("Answer 2");
  await page.getByRole("button", { name: "Previous version" }).click();
  await expect(replies(page)).toContainText("Answer 1");
  await ask(page, "Next");
  expect(asked.at(-1)).toEqual(["Q", "Answer 1", "Next"]);
  await page.getByRole("button", { name: "Next version" }).click();
  await expect(bubbles(page)).toHaveText(["Q"]);
});

test("chats saved by the older app still open", async ({ page }) => {
  await page.evaluate(
    () =>
      new Promise<void>((done) => {
        const open = indexedDB.open("almail");
        open.onsuccess = () => {
          const chat = {
            id: "old", title: "Old chat", pinned: false, updatedAt: Date.now(),
            messages: [
              { id: "a", role: "user", text: "Old question", at: 1, files: [], tools: ["search", "think"] },
              { id: "b", role: "assistant", text: "Old answer", at: 2, tools: ["search"] },
              { id: "c", role: "user", text: "Second", at: 3 },
              { id: "d", role: "assistant", text: "", at: 4, status: "error", error: "Some old words" },
            ],
          };
          const write = open.result.transaction("chats", "readwrite");
          write.objectStore("chats").put(chat, "old");
          write.oncomplete = () => done();
        };
      }),
  );
  await page.goto("/#/chat/old");
  await page.reload();
  await expect(bubbles(page)).toHaveText(["Old question", "Second"]);
  await expect(replies(page).first()).toContainText("Old answer");
  await expect(page.getByText("Something went wrong")).toBeVisible();
  await ask(page, "New question");
  await expect(bubbles(page)).toHaveCount(3);
});

test("two tabs keep each other's messages, and a deleted chat stays deleted", async ({ page, context }) => {
  await ask(page, "Start");
  const other = await context.newPage();
  await other.goto(page.url());
  await expect(bubbles(other)).toHaveText(["Start"]);

  await ask(other, "From B");
  await expect(bubbles(page)).toHaveText(["Start", "From B"]);
  // Both at once, so neither has heard from the other yet.
  await Promise.all([send(page, "A again"), send(other, "B again")]);
  await Promise.all([finished(page), finished(other)]);
  await page.reload();
  const all = await page.evaluate(
    () =>
      new Promise<string[]>((done) => {
        const open = indexedDB.open("almail");
        open.onsuccess = () => {
          const read = open.result.transaction("chats").objectStore("chats").getAll();
          read.onsuccess = () => done(read.result[0].messages.filter((m: any) => m.role === "user").map((m: any) => m.text));
        };
      }),
  );
  expect(all.sort()).toEqual(["A again", "B again", "From B", "Start"]);

  await openSidebar(page);
  await page.getByRole("button", { name: "Options for Start" }).click();
  await page.getByRole("menuitem", { name: "Delete" }).click();
  await expect(other.getByRole("heading", { name: "How can I help?" })).toBeVisible();
  await other.reload();
  await expect(other.locator(".chat-link")).toHaveCount(0);
});

test("a starter goes in front of what was typed", async ({ page }) => {
  await box(page).fill("why is the sky blue");
  await page.getByRole("button", { name: "Explain a topic" }).click();
  await expect(box(page)).toHaveValue("Explain in simple terms: why is the sky blue");
  await page.getByRole("button", { name: "Write an email" }).click();
  await expect(box(page)).toHaveValue("Write a short email to why is the sky blue");
});

test("an unsent message survives a reload, on the home screen and in a chat", async ({ page }) => {
  await box(page).fill("not sent yet");
  await page.reload();
  await expect(box(page)).toHaveValue("not sent yet");
  await ask(page, "Hello");
  await box(page).fill("half");
  await page.reload();
  await expect(box(page)).toHaveValue("half");
  await ask(page, "whole");
  await page.reload();
  await expect(box(page)).toHaveValue("");
});

test("pasting cells takes the words, and pasting a picture takes the picture", async ({ page }) => {
  const png = { name: "image.png", type: "image/png", body: "x" };
  // Not prevented means the browser carries on and pastes the text.
  expect(await transfer(page, "#message", "paste", [png], "A1\tB1")).toBe(false);
  await expect(page.locator(".file")).toHaveCount(0);
  expect(await transfer(page, "#message", "paste", [{ name: "a.txt", type: "text/plain", body: "hi" }])).toBe(true);
  await expect(page.getByRole("button", { name: "Open a.txt" })).toBeVisible();
});

test("a file dropped anywhere is attached", async ({ page }) => {
  expect(await transfer(page, "body", "drop", [{ name: "a.txt", type: "text/plain", body: "hi" }])).toBe(true);
  await expect(page.getByRole("button", { name: "Open a.txt" })).toBeVisible();
});

test("words heard after sending don't come back", async ({ page }) => {
  await ask(page, "Hello");
  await page.getByRole("button", { name: "Voice typing" }).click();
  await page.evaluate(() => (window as any).heard("spoken words"));
  await expect(box(page)).toHaveValue("spoken words");
  await page.getByRole("button", { name: "Send message" }).click();
  await page.evaluate(() => (window as any).heard("spoken words again"));
  await finished(page);
  await expect(box(page)).toHaveValue("");
  await expect(bubbles(page)).toHaveText(["Hello", "spoken words"]);
});

test("Esc stops a reply wherever the cursor is, but closes an open window first", async ({ page }) => {
  test.skip(phone(), "No keyboard on a phone");
  await send(page, "Hello");
  await page.locator(".note").click();
  await openSettings(page);
  await page.keyboard.press("Escape");
  await expect(page.getByRole("dialog")).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Stop reply" })).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.getByText("This reply was stopped.")).toBeVisible();
});

test("chats can be backed up, deleted and restored", async ({ page }) => {
  await ask(page, "Keep me");
  await openSettings(page);
  const download = page.waitForEvent("download");
  await page.getByRole("button", { name: "Back up" }).click();
  const path = await (await download).path();
  await page.getByRole("button", { name: "Delete all", exact: true }).click();
  await page.getByRole("button", { name: "Delete all", exact: true }).click();
  await openSettings(page);
  const picker = page.locator('dialog input[type="file"]');
  await picker.setInputFiles({ name: "x.json", mimeType: "application/json", buffer: Buffer.from("{}") });
  await expect(page.getByText("isn't an Almail AI backup")).toBeVisible();
  await picker.setInputFiles(path);
  await expect(page.getByText("1 chat restored")).toBeVisible();
  await page.reload();
  await openSidebar(page);
  await page.locator(".chat-link", { hasText: "Keep me" }).click();
  await expect(bubbles(page)).toHaveText(["Keep me"]);
});

test("a temporary chat leaves nothing behind", async ({ page }) => {
  await page.getByRole("button", { name: "Temporary chat" }).click();
  await expect(page.getByText("This chat won't be saved.")).toBeVisible();
  await ask(page, "Secret");
  await box(page).fill("secret draft");
  await openSidebar(page);
  await expect(page.locator(".chat-link")).toHaveCount(0);
  await page.waitForTimeout(500);
  await page.reload();
  await expect(page.getByRole("heading", { name: "How can I help?" })).toBeVisible();
  await expect(box(page)).toHaveValue("");
  await openSidebar(page);
  await expect(page.locator(".chat-link")).toHaveCount(0);
});
