import { ArrowDown } from "lucide-react";
import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { useConnection } from "../api/chat";
import { useText } from "../i18n";
import { highlight } from "../lib/highlight";
import { currentPath, versionsOf } from "../lib/tree";
import { isBusy, sendMessage, stopReply, useChats } from "../store/chats";
import { NEW_CHAT } from "../store/drafts";
import { Composer, type ComposerHandle } from "./Composer";
import { loadMarkdown, MessageRow } from "./MessageRow";

export function ChatView({ chatId, onPrivacy }: { chatId: string | null; onPrivacy: () => void }) {
  const t = useText();
  const live = useConnection((state) => state.live);
  const chat = useChats((state) => (chatId ? state.chats[chatId] : undefined));
  const temporary = useChats((state) => state.temporary) || Boolean(chat?.temporary);
  const found = useChats((state) => state.found);
  const composer = useRef<ComposerHandle>(null);
  const { scrollRef, contentRef, atBottom, toBottom, letGo } = useStickToBottom();

  const messages = chat ? currentPath(chat) : [];
  const busy = isBusy(chat);

  // Esc stops the reply wherever the cursor is, unless something else is open to close.
  useEffect(() => {
    if (!busy || !chatId) return;
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== "Escape" || event.isComposing) return;
      if (!document.querySelector("dialog[open], :popover-open, main[inert]")) stopReply(chatId);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [busy, chatId]);

  // Go to a search result, once its formatting has settled.
  useLayoutEffect(() => {
    if (!found) return;
    letGo();
    let clear = () => {};
    let left = false;
    void loadMarkdown().then(() =>
      requestAnimationFrame(() => {
        const row = document.getElementById(found.messageId);
        if (!left && row) clear = highlight(row, found.query);
      }),
    );
    return () => {
      left = true;
      clear();
    };
  }, [found]);

  const composerBox = (
    <Composer
      ref={composer}
      draftKey={chatId ?? NEW_CHAT}
      keepDraft={!temporary}
      busy={busy}
      onSend={(draft) => {
        sendMessage(draft);
        toBottom();
      }}
      onStop={() => chatId && stopReply(chatId)}
    />
  );
  const note = (
    <p className="note">
      <span>
        {live ? t.noteLive : t.notePreview} <button onClick={onPrivacy}>{t.notePrivacy}</button>
      </span>
    </p>
  );

  if (!chat) {
    return (
      <div className="welcome">
        <div className="welcome-center">
          <h2>{temporary ? t.temporary : t.greeting}</h2>
          {temporary ? <p className="welcome-hint">{t.temporaryHint}</p> : null}
          {composerBox}
          <ul className="starters">
            {t.starters.map(({ label, text }) => (
              <li key={label}>
                <button onClick={() => composer.current?.begin(text)}>{label}</button>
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
          {messages.map((message, index) => {
            const versions = versionsOf(chat, message);
            return (
              <MessageRow
                key={message.id}
                chatId={chat.id}
                message={message}
                last={index === messages.length - 1}
                busy={busy}
                version={versions.indexOf(message) + 1}
                versions={versions.length}
              />
            );
          })}
        </div>
      </div>
      <div className="dock">
        {!atBottom ? (
          <button className="icon-button to-bottom" onClick={toBottom} aria-label={t.toBottom}>
            <ArrowDown />
          </button>
        ) : null}
        {composerBox}
        {note}
      </div>
      <p className="visually-hidden" role="status">
        {busy ? t.replying : ""}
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

  const letGo = () => {
    stuck.current = false;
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

  return { scrollRef, contentRef, atBottom, toBottom, letGo };
}
