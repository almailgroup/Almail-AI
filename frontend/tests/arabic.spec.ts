import { expect, fakeVoice, live, openSettings, type Page, phone, say, test } from "./helpers";

const arabicSend = (page: Page) => page.getByRole("button", { name: "إرسال الرسالة" });

/** Anything still in English, apart from the name and the language list. */
const english = (page: Page) =>
  page.evaluate(() => {
    const words = [document.body.innerText, ...[...document.querySelectorAll("[aria-label], [placeholder], [title]")].flatMap((node) => ["aria-label", "placeholder", "title"].map((name) => node.getAttribute(name) ?? ""))];
    return words.join("\n").replace(/Almail AI|English|Gemini|Google/g, "").match(/[A-Za-z]{2,}/g) ?? [];
  });

test("switching to Arabic turns the whole page around", async ({ page }) => {
  await page.goto("/");
  await openSettings(page);
  await page.getByText("العربية", { exact: true }).click();
  await expect(page.locator("html")).toHaveAttribute("dir", "rtl");
  expect(await english(page)).toEqual([]);
  await page.reload();
  await expect(page.locator("html")).toHaveAttribute("lang", "ar");
  await expect(page.getByRole("heading", { name: "كيف يمكنني مساعدتك؟" })).toBeVisible();
  expect(await english(page)).toEqual([]);

  await page.getByRole("textbox", { name: "الرسالة", exact: true }).fill("مرحبا");
  await arabicSend(page).click();
  await expect(arabicSend(page)).toBeVisible({ timeout: 10_000 });
  expect(await english(page)).toEqual([]);

  if (phone()) await page.getByRole("button", { name: "فتح القائمة الجانبية" }).click();
  await expect(page.locator(".sidebar")).toBeInViewport({ ratio: 1 });
  const sidebar = (await page.locator(".sidebar").boundingBox())!;
  expect(Math.round(sidebar.x + sidebar.width)).toBe(page.viewportSize()!.width);
  await page.getByRole("button", { name: "خيارات مرحبا" }).click();
  await expect(page.getByRole("menu", { name: "خيارات مرحبا" })).toBeInViewport({ ratio: 1 });
  expect(await english(page)).toEqual([]);
  expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(0);
});

test.describe("in an Arabic browser", () => {
  test.use({ locale: "ar-KW" });
  test("opens in Arabic by itself", async ({ page }) => {
    await page.goto("/");
    await expect(page.locator("html")).toHaveAttribute("dir", "rtl");
  });
});

test("voice typing can listen in Arabic in an English browser, and remembers it", async ({ page }) => {
  await page.addInitScript(fakeVoice);
  await page.goto("/");
  const listening = () => page.evaluate(() => (window as any).listening);
  await page.getByRole("button", { name: "Voice typing" }).click();
  expect(await listening()).toBe("en-US");
  await page.evaluate(() => (window as any).heard("Hello"));
  await page.getByRole("button", { name: "Listening in English" }).click();
  await expect.poll(listening).toBe("ar-KW");
  await page.evaluate(() => (window as any).heard("مرحبا"));
  await expect(page.getByRole("textbox", { name: "Message", exact: true })).toHaveValue("Hello مرحبا");
  await page.reload();
  await page.getByRole("button", { name: "Voice typing" }).click();
  expect(await listening()).toBe("ar-KW");
});

test("replies are read aloud in their own language", async ({ page, worker }) => {
  await page.addInitScript(() => {
    const spoken: string[] = ((window as any).spoken = []);
    speechSynthesis.getVoices = () => [];
    speechSynthesis.speak = (utterance) => void spoken.push(`${utterance.lang}: ${utterance.text}`);
  });
  worker.answer = live(() => say("**مرحبا** بك\n\nكيف حالك؟"));
  await page.goto("/");
  await page.getByRole("textbox", { name: "Message", exact: true }).fill("Greet me");
  await page.getByRole("button", { name: "Send message" }).click();
  await page.getByRole("button", { name: "Read aloud" }).click();
  expect(await page.evaluate(() => (window as any).spoken)).toEqual(["ar-KW: مرحبا بك", "ar-KW: كيف حالك؟"]);
});
