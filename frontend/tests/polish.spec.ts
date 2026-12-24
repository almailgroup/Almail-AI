import { ask, expect, live, openSettings, openSidebar, pdf, phone, replies, say, send, test } from "./helpers";

test("every kind of math is drawn, and prices are left alone", async ({ page, worker }) => {
  worker.answer = live(() =>
    say("So $\\sum_{i=1}^{6} d_i = 20$ and \\(a_1\\).\n\n$$x = 1$$\n\n1. First\n\n   \\[\n   y = 2\n   \\]\n2. It costs $5 or $10, or US$5 to US$10."),
  );
  await page.goto("/");
  await ask(page, "Math");
  await expect(page.locator("math")).toHaveCount(4);
  await expect(page.locator(".markdown")).toContainText("It costs $5 or $10, or US$5 to US$10.");
  await expect(page.locator(".markdown ol")).toHaveCount(1);
});

test("messages show in front of Settings", async ({ page }) => {
  await page.goto("/");
  await openSettings(page);
  await page.locator('dialog input[type="file"]').setInputFiles({ name: "x.json", mimeType: "application/json", buffer: Buffer.from("{}") });
  const toast = page.locator(".toast");
  await expect(toast).toContainText("isn't an Almail AI backup");
  const onTop = await toast.evaluate((node) => {
    const { x, y, width, height } = node.getBoundingClientRect();
    return node.contains(document.elementFromPoint(x + width / 2, y + height / 2));
  });
  expect(onTop).toBe(true);
});

test("says there's no Arabic voice the first time, even if voices load late", async ({ page, worker }) => {
  await page.addInitScript(() => {
    let voices: any[] = [];
    speechSynthesis.getVoices = () => {
      setTimeout(() => (voices = [{ lang: "en-US", name: "English" }]), 50);
      return voices;
    };
    speechSynthesis.speak = () => {};
  });
  worker.answer = live(() => say("مرحبا بك"));
  await page.goto("/");
  await ask(page, "Greet me");
  await page.getByRole("button", { name: "Read aloud" }).click();
  await expect(page.getByText("no voice for that language")).toBeVisible();
});

test("refuses broken PDFs, and names every file it refuses", async ({ page }) => {
  await page.goto("/");
  const file = (name: string, buffer: Buffer) => ({ name, mimeType: name.endsWith("pdf") ? "application/pdf" : "application/zip", buffer });
  await page.locator('.composer input[type="file"]').setInputFiles([
    file("cut.pdf", pdf().subarray(0, 60)),
    file("good.pdf", pdf()),
    file("app.zip", Buffer.from("zip")),
  ]);
  await expect(page.locator(".toast")).toContainText("cut.pdf couldn't be read");
  await expect(page.locator(".toast")).toContainText("app.zip can't be attached");
  await expect(page.locator(".composer .file")).toHaveText(["good.pdf"]);
});

test("a limit says when it ends, and Try again waits for that", async ({ page, worker }) => {
  const ready = live(() => say("Back again"));
  let refuse = true;
  worker.answer = (route) => (route.request().method() === "POST" && refuse ? route.fulfill({ status: 429, json: { error: "limit", retryAfter: 3 } }) : ready(route));
  await page.goto("/");
  await send(page, "Hi");
  await expect(page.locator(".error")).toContainText(/Try again in [123] seconds?\./);
  const button = page.locator(".error").getByRole("button", { name: "Try again" });
  await expect(button).toBeDisabled();
  refuse = false;
  await button.click();
  await expect(replies(page)).toContainText("Back again");
});

test("today's limit says what time it ends", async ({ page, worker }) => {
  const ready = live(() => []);
  worker.answer = (route) => (route.request().method() === "POST" ? route.fulfill({ status: 429, json: { error: "daily", retryAfter: 7200 } }) : ready(route));
  await page.goto("/");
  await send(page, "Hi");
  await expect(page.locator(".error")).toContainText(/today's message limit\. Try again after \d+:\d\d/);
});

test("chats about different things get different names", async ({ page }) => {
  await page.goto("/");
  const titles = ["What is the difference between TCP and UDP?", "What is the difference between RAM and ROM?", "ما هو الفرق بين القرض والإيجار"];
  for (const [index, text] of titles.entries()) {
    if (index) await page.goto("/");
    await ask(page, text);
  }
  await openSidebar(page);
  await expect(page.locator(".chat-link")).toHaveText(["القرض والإيجار", "RAM and ROM", "TCP and UDP"]);
});

test("the privacy note is one tap away", async ({ page, worker }) => {
  worker.answer = live(() => []);
  await page.goto("/");
  await page.getByRole("button", { name: "Privacy" }).click();
  await expect(page.getByText("sent to Google's Gemini")).toBeInViewport();
});

test("buttons are big enough for a thumb, and nothing spills on a narrow phone", async ({ page, worker }) => {
  test.skip(!phone(), "Only on touch screens");
  worker.answer = live(() => say("| One | Two | Three | Four | Five | Six |\n|--|--|--|--|--|--|\n| Something | Something | Something | Something | Something | Something |"));
  await page.setViewportSize({ width: 320, height: 640 });
  await page.goto("/");
  await ask(page, "Table");
  await page.locator(".reply .actions").getByRole("button", { name: "Try again" }).click();
  await expect(page.getByRole("group", { name: "Version 2 of 2" })).toBeVisible();
  const small = await page.evaluate(() =>
    [...document.querySelectorAll<HTMLElement>(".actions button, .composer button, .topbar button")]
      .map((node) => node.getBoundingClientRect())
      .filter(({ width, height }) => width && (width < 44 || height < 44)).length,
  );
  expect(small).toBe(0);
  const spill = () => page.evaluate(() => {
    const scroller = document.querySelector(".scroller")!;
    return Math.max(document.documentElement.scrollWidth - innerWidth, scroller.scrollWidth - scroller.clientWidth);
  });
  expect(await spill()).toBeLessThanOrEqual(0);
  // The side with more to see fades out.
  const fade = () => page.locator(".table-scroll").evaluate((node) => getComputedStyle(node).getPropertyValue("--cut-end"));
  expect(await fade()).toBe("40px");
  await page.locator(".table-scroll").evaluate((node) => (node.scrollLeft = 9999));
  await expect.poll(fade).toBe("0px");
});

test("a photo still being read isn't lost when another chat is opened", async ({ page }) => {
  await page.addInitScript(() => {
    const real = window.createImageBitmap;
    (window as any).createImageBitmap = async (...args: [any]) => {
      await new Promise((resolve) => setTimeout(resolve, 600));
      return real(...args);
    };
  });
  await page.goto("/");
  await ask(page, "First");
  await page.locator('.composer input[type="file"]').setInputFiles("public/assets/icon-192.png");
  await openSidebar(page);
  await page.locator(".sidebar").getByRole("button", { name: "New chat" }).click();
  await page.waitForTimeout(900);
  await page.goBack();
  await expect(page.locator(".composer .file")).toHaveCount(1);
});

test("ordinary first messages keep their whole title", async ({ page }) => {
  await page.goto("/");
  const titles = ["كيف حالك؟", "What is it called when you can't sleep?", "Explain this", "السلام عليكم ورحمة الله وبركاته"];
  for (const [index, text] of titles.entries()) {
    if (index) await page.goto("/");
    await ask(page, text);
  }
  await openSidebar(page);
  await expect(page.locator(".chat-link")).toHaveText(titles.map((title) => title.replace(/[?؟]$/, "")).reverse());
});

test("an Arabic reply that starts with code still reads right to left", async ({ page, worker }) => {
  worker.answer = live(() => say("```python\nprint(1)\n```\n\nهذا الكود يطبع رقمًا."));
  await page.goto("/");
  await ask(page, "Code");
  await expect(page.locator(".markdown")).toHaveAttribute("dir", "rtl");
});

test("Stop works while the first check is still waiting", async ({ page, worker }) => {
  worker.answer = () => new Promise(() => {});
  await page.goto("/");
  await send(page, "Hello");
  await page.getByRole("button", { name: "Stop reply" }).click();
  await expect(page.getByText("This reply was stopped.")).toBeVisible({ timeout: 2000 });
});

test.describe("in Kuwait", () => {
  test.use({ timezoneId: "Asia/Kuwait", locale: "ar-KW" });
  test("a limit that ends after midnight says it's tomorrow", async ({ page, worker }) => {
    const ready = live(() => []);
    worker.answer = (route) => (route.request().method() === "POST" ? route.fulfill({ status: 429, json: { error: "daily", retryAfter: 61200 } }) : ready(route));
    await page.clock.install({ time: new Date("2026-12-24T07:00:00Z") });
    await page.goto("/");
    await page.locator("#message").fill("مرحبا");
    await page.locator("#message").press("Enter");
    await expect(page.locator(".error")).toContainText("3:00 ص غدًا.");
  });
});
