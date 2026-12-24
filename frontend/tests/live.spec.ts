import { ask, expect, live, openSettings, openSidebar, pdf, replies, say, send, test } from "./helpers";

test("talks to the Worker once it's installed", async ({ page, worker }) => {
  let body: any;
  worker.answer = live((sent) => {
    body = sent;
    return [{ type: "text", text: "Real " }, { type: "text", text: "**answer**" }, { type: "done" }];
  });
  await page.goto("/");
  await expect(page.locator(".note", { hasText: "Don't share anything confidential." })).toBeVisible();
  await openSettings(page);
  await expect(page.getByText("sent to Google's Gemini")).toBeVisible();
  await page.getByRole("textbox", { name: "Instructions" }).fill("Be brief");
  await page.keyboard.press("Escape");
  await page.getByRole("button", { name: "Add files and tools" }).click();
  await page.getByRole("menuitemcheckbox", { name: "Think longer" }).click();
  await ask(page, "Hi");
  await expect(replies(page).locator("strong")).toHaveText("answer");
  expect(body).toEqual({ messages: [{ role: "user", text: "Hi", files: [] }], instructions: "Be brief", think: true });
});

test("explains each problem, and keeps what arrived before a reply was cut off", async ({ page, worker }) => {
  const ready = live(() => []);
  const answers = [
    (route: any) => route.fulfill({ status: 429, json: { error: "limit" } }),
    (route: any) => route.abort(),
    live(() => [{ type: "error", code: "quota" }]),
    live(() => [{ type: "text", text: "Half a" }]),
    live(() => say("All good")),
  ];
  worker.answer = (route) => (route.request().method() === "GET" ? ready(route) : answers.shift()!(route));
  await page.goto("/");
  await send(page, "Hi");
  const problem = page.getByRole("alert");
  for (const words of ["sending messages very quickly", "Check your connection", "reached its limit", "cut off before the end"]) {
    await expect(problem).toContainText(words);
    if (words.startsWith("cut")) await expect(replies(page)).toContainText("Half a");
    const box = page.locator(".error");
    if (!words.startsWith("cut")) await box.getByRole("button", { name: "Try again" }).click();
    else {
      await expect(box.getByRole("button", { name: "Continue" })).toBeVisible();
      await page.locator(".actions").getByRole("button", { name: "Try again" }).click();
    }
  }
  await expect(replies(page)).toContainText("All good");
  // Empty failures aren't kept as versions. The half reply is.
  await expect(page.getByRole("group", { name: "Version 2 of 2" })).toBeVisible();
});

test("says it's offline when the Worker can't be reached at all", async ({ page, worker }) => {
  worker.answer = (route) => route.abort();
  await page.goto("/");
  await send(page, "Hi");
  await expect(page.getByRole("alert")).toContainText("Check your connection");
});

test("names older attachments instead of sending them forever", async ({ page, worker }) => {
  let messages: any[] = [];
  worker.answer = live((body) => {
    messages = body.messages;
    return say("Ok");
  });
  await page.goto("/");
  for (const name of ["one.pdf", "two.pdf"]) {
    await page.locator('.composer input[type="file"]').setInputFiles({ name, mimeType: "application/pdf", buffer: pdf(5 * 1024 * 1024) });
    await expect(page.locator(".composer .file")).toHaveCount(1);
    await ask(page, `Read ${name}`);
  }
  expect(messages[0].files).toEqual([]);
  expect(messages[0].text).toContain("one.pdf");
  expect(messages[2].files).toHaveLength(1);
});

test("a chat is named after its subject, not the starter", async ({ page, worker }) => {
  worker.answer = live(() => say("Ok"));
  await page.goto("/");
  await ask(page, "Explain in simple terms: how rockets steer");
  await openSidebar(page);
  await expect(page.locator(".chat-link")).toHaveText("How rockets steer");
});
