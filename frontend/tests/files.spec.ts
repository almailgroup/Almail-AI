import { strToU8, zipSync } from "fflate";
import { ask, bubbles, edit, expect, finished, live, openSidebar, pdf, replies, say, test } from "./helpers";

const fixture = (name: string) => `tests/fixtures/${name}`;

test("reads Word, Excel and PowerPoint files", async ({ page, worker }) => {
  let files: any[] = [];
  worker.answer = live((body) => {
    files = body.messages.at(-1).files;
    return say("Read");
  });
  await page.goto("/");
  await page.locator('.composer input[type="file"]').setInputFiles(["plan.docx", "sales.xlsx", "launch.pptx"].map(fixture));
  await expect(page.locator(".file")).toHaveCount(3);
  await page.getByRole("button", { name: "Open plan.docx" }).click();
  await expect(page.getByRole("dialog")).toContainText("Spend less this year.");
  await page.getByRole("dialog").getByRole("button", { name: "Close" }).click();
  await ask(page, "Summarize");
  expect(files.map((file) => file.data)).toEqual([
    "Budget plan\n\nSpend less this year.\n\nItem\tCost\nRent\t900\n\nشكرا لكم",
    "Sheet: Sales\nDate\tShop\tTotal\n2026-03-14\tKuwait City\t0.3\n\t\tTRUE\n\nSheet: Notes\n\tPaid & closed",
    "Slide 1\nLaunch\nShip in May\nNotes: Thank the team\n\nSlide 2\nCosts\nAds\t50",
  ]);
});

test("explains files it can't read", async ({ page }) => {
  await page.goto("/");
  const picker = page.locator('.composer input[type="file"]');
  await picker.setInputFiles(fixture("locked.xlsx"));
  await expect(page.getByText("locked.xlsx has a password")).toBeVisible();
  await picker.setInputFiles(fixture("empty.xlsx"));
  await expect(page.getByText("empty.xlsx has no text")).toBeVisible();
  await picker.setInputFiles({ name: "broken.docx", mimeType: "", buffer: Buffer.from("not a zip") });
  await expect(page.getByText("broken.docx couldn't be read")).toBeVisible();
  await picker.setInputFiles({ name: "huge.pdf", mimeType: "application/pdf", buffer: Buffer.alloc(9 * 1024 * 1024) });
  await expect(page.getByText("huge.pdf is too big")).toBeVisible();
  await picker.setInputFiles(["a", "b"].map((name) => ({ name: `${name}.pdf`, mimeType: "application/pdf", buffer: pdf(5 * 1024 * 1024) })));
  await expect(page.getByText("8 MB in all")).toBeVisible();
  await expect(page.locator(".file")).toHaveCount(1);
});

test("a sent picture opens full size, and stays while its message is edited", async ({ page }) => {
  await page.goto("/");
  await page.locator('.composer input[type="file"]').setInputFiles("public/assets/icon-192.png");
  await page.getByRole("button", { name: "Send message" }).click();
  await finished(page);
  await page.getByRole("button", { name: "Open icon-192.png" }).click();
  await expect(page.getByRole("dialog").getByRole("img")).toBeVisible();
  await expect(page.getByRole("dialog").getByRole("link", { name: "Download" })).toHaveAttribute("download", "icon-192.png");
  await page.keyboard.press("Escape");
  await expect(page.getByRole("dialog")).toHaveCount(0);

  await edit(page, 0, "What is this?");
  await expect(page.locator(".user .file")).toHaveCount(1);
  await page.locator(".user").hover();
  await page.getByRole("button", { name: "Edit message" }).click();
  await page.getByRole("button", { name: "Remove icon-192.png" }).click();
  await page.getByRole("button", { name: "Send", exact: true }).click();
  await finished(page);
  await expect(page.locator(".user .file")).toHaveCount(0);
  await expect(bubbles(page)).toHaveText(["What is this?"]);
});

test("a copied reply has a real table, and no Markdown signs", async ({ page, worker }) => {
  worker.answer = live(() => say("## Plans\n\n| Plan | Seats |\n|--|--|\n| **Solo** | 1 |\n\n1. First\n2. Then\n   - inner\n\n```js\na * b\n```\n\nSo \\(x^2\\).\nOne\nTwo"));
  await page.goto("/");
  await ask(page, "Table");
  await expect(page.locator("math")).toBeVisible();
  await expect(page.locator(".reply br")).toHaveCount(2);
  await page.locator(".reply .actions").getByRole("button", { name: "Copy" }).click();
  await expect(page.locator(".reply .actions").getByRole("button", { name: "Copied" })).toBeVisible();
  const copied = await page.evaluate(async () => {
    const [item] = await navigator.clipboard.read();
    const as = async (type: string) => (await item!.getType(type)).text();
    return { plain: await as("text/plain"), html: await as("text/html") };
  });
  expect(copied.plain).toBe("Plans\n\nPlan\tSeats\nSolo\t1\n\n1. First\n2. Then\n   • inner\n\na * b\n\nSo x^2.\nOne\nTwo");
  expect(copied.html).toMatch(/<table[^>]*>[\s\S]*<strong>Solo<\/strong>/);
  expect(copied.html).not.toMatch(/class=|<button/);
});

test("search shows the match, jumps to it and marks it, even in an old version", async ({ page, worker }) => {
  worker.answer = live(({ messages }) => say(messages.at(-1).text === "First" ? "The pelican landed." : "Filler. ".repeat(400)));
  await page.goto("/");
  for (const text of ["First", "Second", "Third"]) await ask(page, text);
  await edit(page, 0, "Changed");
  await openSidebar(page);
  await page.getByRole("textbox", { name: "Search chats" }).fill("pelican");
  await expect(page.locator(".chat-link small")).toContainText("The pelican landed.");
  await page.locator(".chat-link").click();
  await expect(page.getByText("The pelican landed.").last()).toBeInViewport();
  await expect(replies(page)).toHaveCount(3);
  await expect.poll(() => page.evaluate(() => (CSS as any).highlights.get("found")?.size)).toBe(1);
});

test("says when a file's pictures were left out", async ({ page }) => {
  const parts = {
    "word/document.xml": strToU8('<w:document xmlns:w="w"><w:body><w:p><w:r><w:t>Sales went up.</w:t></w:r></w:p></w:body></w:document>'),
    "word/media/image1.png": strToU8("picture"),
  };
  await page.goto("/");
  await page.locator('.composer input[type="file"]').setInputFiles({ name: "report.docx", mimeType: "", buffer: Buffer.from(zipSync(parts)) });
  await page.getByRole("button", { name: "Open report.docx" }).click();
  await expect(page.getByRole("dialog")).toContainText("Sales went up.");
  await expect(page.getByRole("dialog")).toContainText("pictures or charts, which weren't attached");
});
