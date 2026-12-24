import { Check, Copy } from "lucide-react";
import { type ComponentProps, memo, useRef } from "react";
import ReactMarkdown, { type Components } from "react-markdown";
import rehypeHighlight from "rehype-highlight";
import rehypeKatex from "rehype-katex";
import remarkBreaks from "remark-breaks";
import remarkGfm from "remark-gfm";
import remarkMath from "remark-math";
import { useText } from "../i18n";
import { normalizeMath } from "../lib/math";
import { useCopy } from "../lib/useCopy";

const components: Components = {
  pre: ({ node, ...props }) => <CodeBlock {...props} />,
  table: ({ node, ...props }) => (
    <div className="table-scroll">
      <table {...props} />
    </div>
  ),
  a: ({ node, ...props }) => <a {...props} target="_blank" rel="noopener noreferrer" />,
  // Pictures become links. Loading one would tell the site it's on about the user.
  img: ({ src, alt }) => (
    <a href={typeof src === "string" ? src : undefined} target="_blank" rel="noopener noreferrer">{alt || src}</a>
  ),
};

const CODE_AND_MATH = /```[^]*?(?:```|$)|`[^`\n]*`|\\\([^]*?\\\)|\\\[[^]*?\\\]|\$\$[^]*?\$\$/g;

/** The first letter outside code and math decides. */
const directionOf = (text: string) => (/^\P{L}*[\p{Script=Arabic}\p{Script=Hebrew}]/u.test(text.replace(CODE_AND_MATH, "")) ? "rtl" : "ltr");

/** Renders a reply. Raw HTML in the text is shown as text, never run. */
export default memo(function Markdown({ text }: { text: string }) {
  return (
    <div className="markdown" dir={directionOf(text)}>
      <ReactMarkdown
        remarkPlugins={[remarkGfm, remarkBreaks, [remarkMath, { singleDollarTextMath: false }]]}
        rehypePlugins={[[rehypeKatex, { output: "mathml" }], [rehypeHighlight, { detect: false }]]}
        components={components}
      >
        {normalizeMath(text)}
      </ReactMarkdown>
    </div>
  );
});

function CodeBlock({ children, ...props }: ComponentProps<"pre">) {
  const ref = useRef<HTMLPreElement>(null);
  const t = useText();
  const [copied, copy] = useCopy();
  const className = (children as { props?: { className?: string } } | undefined)?.props?.className ?? "";
  const language = /language-(\S+)/.exec(className)?.[1] ?? "text";
  return (
    <div className="code" dir="ltr">
      <div className="code-head">
        <span>{language}</span>
        <button onClick={() => copy(ref.current?.textContent?.replace(/\n$/, "") ?? "")}>
          {copied ? <Check /> : <Copy />}
          {copied ? t.copied : t.copy}
        </button>
      </div>
      <pre ref={ref} tabIndex={0} {...props}>{children}</pre>
    </div>
  );
}
