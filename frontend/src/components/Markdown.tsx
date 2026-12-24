import { Check, Copy } from "lucide-react";
import { type ComponentProps, memo, useRef } from "react";
import ReactMarkdown, { type Components, defaultUrlTransform } from "react-markdown";
import rehypeHighlight from "rehype-highlight";
import rehypeKatex from "rehype-katex";
import remarkGfm from "remark-gfm";
import remarkMath from "remark-math";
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
  // Only images that arrive with the reply are drawn. Loading one from an
  // address in the text would tell that site about the user.
  img: ({ src, alt }) =>
    typeof src === "string" && src.startsWith("data:image/") ? (
      <img src={src} alt={alt ?? ""} />
    ) : (
      <a href={typeof src === "string" ? src : undefined} target="_blank" rel="noopener noreferrer">{alt || "Image"}</a>
    ),
};

const urlTransform = (url: string, key: string) =>
  key === "src" && url.startsWith("data:image/") ? url : defaultUrlTransform(url);

/** Renders a reply. Raw HTML in the text is shown as text, never run. */
export default memo(function Markdown({ text }: { text: string }) {
  return (
    <div className="markdown" dir="auto">
      <ReactMarkdown
        remarkPlugins={[remarkGfm, [remarkMath, { singleDollarTextMath: false }]]}
        rehypePlugins={[[rehypeKatex, { output: "mathml" }], [rehypeHighlight, { detect: false }]]}
        components={components}
        urlTransform={urlTransform}
      >
        {normalizeMath(text)}
      </ReactMarkdown>
    </div>
  );
});

function CodeBlock({ children, ...props }: ComponentProps<"pre">) {
  const ref = useRef<HTMLPreElement>(null);
  const [copied, copy] = useCopy();
  const className = (children as { props?: { className?: string } } | undefined)?.props?.className ?? "";
  const language = /language-(\S+)/.exec(className)?.[1] ?? "text";
  return (
    <div className="code" dir="ltr">
      <div className="code-head">
        <span>{language}</span>
        <button onClick={() => copy(ref.current?.textContent?.replace(/\n$/, "") ?? "")}>
          {copied ? <Check /> : <Copy />}
          {copied ? "Copied" : "Copy"}
        </button>
      </div>
      <pre ref={ref} tabIndex={0} {...props}>{children}</pre>
    </div>
  );
}
