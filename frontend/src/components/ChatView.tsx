import { ArrowDown } from "lucide-react";
import { useLayoutEffect, useRef, useState } from "react";
import { isPreview } from "../api/chat";
import { sendMessage, stopReply, useChats } from "../store/chats";
import { Composer, type ComposerHandle } from "./Composer";
import { MessageRow } from "./MessageRow";

const STARTERS = [
  { label: "Write an email", text: "Write a short email to " },
  { label: "Explain a topic", text: "Explain in simple terms: " },
  { label: "Summarize a text", text: "Summarize the key points of this:\n\n" },
  { label: "Review code", text: "Review this code and point out any problems:\n\n" },
];

export function ChatView({ chatId }: { chatId: string | null }) {
  const chat = useChats((state) => (chatId ? state.chats[chatId] : undefined));
  const composer = useRef<ComposerHandle>(null);
  const { scrollRef, contentRef, atBottom, toBottom } = useStickToBottom();

  const messages = chat?.messages ?? [];
  const busy = messages.at(-1)?.status === "streaming";

  const composerBox = (
    <div className="composer-wrap">
      <Composer
        ref={composer}
        draftKey={chatId ?? "new"}
        busy={busy}
        onSend={(draft) => {
          sendMessage(draft);
          toBottom();
        }}
        onStop={() => chatId && stopReply(chatId)}
      />
    </div>
  );
  const note = (
    <p className="note">
      {isPreview ? "Preview: replies are samples until an AI model is connected." : "Almail AI can make mistakes. Check important details."}
    </p>
  );

  if (!chat) {
    return (
      <div className="welcome">
        <div className="welcome-center">
          <h2>How can I help?</h2>
          {composerBox}
          <ul className="starters">
            {STARTERS.map(({ label, text }) => (
              <li key={label}>
                <button onClick={() => composer.current?.fill(text)}>{label}</button>
              </li>
            ))}
          </ul>
        </div>
        {note}
      </div>
    );
  }

  return (
    <div className="conversation">
      <div className="scroller" ref={scrollRef} tabIndex={-1}>
        <div className="messages" ref={contentRef}>
          {messages.map((message, index) => (
            <MessageRow key={message.id} chatId={chat.id} message={message} last={index === messages.length - 1} busy={busy} />
          ))}
        </div>
      </div>
      <div className="dock">
        {!atBottom ? (
          <button className="icon-button to-bottom" onClick={toBottom} aria-label="Scroll to latest message">
            <ArrowDown />
          </button>
        ) : null}
        {composerBox}
        {note}
      </div>
      <p className="visually-hidden" role="status">
        {busy ? "Almail AI is replying" : ""}
      </p>
    </div>
  );
}

/** Follows new text down the page, and lets go as soon as the reader scrolls up. */
function useStickToBottom() {
  const scrollRef = useRef<HTMLDivElement>(null);
  const contentRef = useRef<HTMLDivElement>(null);
  const stuck = useRef(true);
  const [atBottom, setAtBottom] = useState(true);

  const toBottom = () => {
    stuck.current = true;
    scrollRef.current?.scrollTo({ top: scrollRef.current.scrollHeight });
  };

  useLayoutEffect(() => {
    const scroller = scrollRef.current;
    const content = contentRef.current;
    if (!scroller || !content) return;
    let lastTop = 0;
    const onScroll = () => {
      const gap = scroller.scrollHeight - scroller.clientHeight - scroller.scrollTop;
      if (gap < 24) stuck.current = true;
      else if (scroller.scrollTop < lastTop) stuck.current = false;
      lastTop = scroller.scrollTop;
      setAtBottom(stuck.current || gap < 120);
    };
    const observer = new ResizeObserver(() => {
      if (stuck.current) scroller.scrollTop = scroller.scrollHeight;
      else onScroll();
    });
    observer.observe(content);
    observer.observe(scroller);
    scroller.addEventListener("scroll", onScroll, { passive: true });
    return () => {
      observer.disconnect();
      scroller.removeEventListener("scroll", onScroll);
    };
  }, []);

  return { scrollRef, contentRef, atBottom, toBottom };
}
