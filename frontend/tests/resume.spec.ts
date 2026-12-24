import { cutBack, join } from "../src/lib/resume";
import { expect, test } from "./helpers";

const CODE = "Use this:\n\n```js\nadd(1, 2);\n```";
const cases: [name: string, before: string, more: string, whole: string][] = [
  ["after a code block", `${CODE}\n\n`, "This adds them.\n\n## Notes", `${CODE}\n\nThis adds them.\n\n## Notes`],
  ["right at the end of a code block", CODE, "This adds them.", `${CODE}\n\nThis adds them.`],
  ["after a heading", "## Why it works:\n\n", "Light bends.", "## Why it works:\n\nLight bends."],
  ["after an Arabic heading", "## الخطوات:\n\n", "افتح الصفحة.", "## الخطوات:\n\nافتح الصفحة."],
  ["between list items", "- one\n", "- two\n- three", "- one\n- two\n- three"],
  ["inside code", "```js\nconst a = 1;\nconst b", "const b = 2;\n```", "```js\nconst a = 1;\nconst b = 2;\n```"],
  ["in the middle of a word", "The sky is bl", "blue today.", "The sky is blue today."],
  ["before a comma", "First run `npm install`", ", then open it.", "First run `npm install`, then open it."],
  ["at an opening mark", "Never do this. It is **", "**very dangerous** for you.", "Never do this. It is **very dangerous** for you."],
  ["with the ending said again", "One. Light bends as it goes.", "Light bends as it goes. Blue bends most.", "One. Light bends as it goes. Blue bends most."],
];
for (const [name, before, more, whole] of cases) {
  test(`carries on ${name}`, () => expect(join(cutBack(before)!, more)).toBe(whole));
}

test("answers afresh if there was only a word", () => expect(cutBack("The")).toBeNull());
