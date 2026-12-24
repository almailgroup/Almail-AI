import { Check, Copy, FileText, Pencil, RotateCcw, Square, Volume2 } from "lucide-react";
import { lazy, memo, Suspense, useEffect, useRef, useState } from "react";
import { canSpeak, speak } from "../lib/speech";
import { TOOLS } from "../lib/tools";
import type { Message } from "../lib/types";
import { editMessage, retryReply } from "../store/chats";
import { useCopy } from "../lib/useCopy";

// Highlighting and math are heavy, so they load after the app is on screen.
const loadMarkdown = () => import("./Markdown");
const Markdown = lazy(loadMarkdown);
setTimeout(loadMarkdown, 1500);

interface MessageRowProps {
  chatId: string;
  message: Message;
  last: boolean;
  /** A reply is being written, so nothing earlier can be changed. */
  busy: boolean;
}

export const MessageRow = memo(function MessageRow(props: MessageRowProps) {
  return props.message.role === "user" ? <UserMessage {...props} /> : <Reply {...props} />;
});

function UserMessage({ chatId, message, busy }: MessageRowProps) {
  const [editing, setEditing] = useState(false);

  if (editing) {
    return <EditMessage message={message} onCancel={() => setEditing(false)} onSave={(text) => editMessage(chatId, message.id, text)} />;
  }

  return (
    <article className="message user" aria-label="You">
      {message.files?.length ? (
        <ul className="files">
          {message.files.map((file) => (
            <li key={file.id} className="file" data-kind={file.kind}>
              {file.kind === "image" ? <img src={file.data} alt={file.name} /> : <><FileText /><span>{file.name}</span></>}
            </li>
          ))}
        </ul>
      ) : null}
      {message.text ? <div className="bubble" dir="auto">{message.text}</div> : null}
      <div className="actions">
        {message.text ? <CopyButton text={message.text} /> : null}
        {!busy ? (
          <button className="icon-button small" onClick={() => setEditing(true)} aria-label="Edit message" title="Edit">
            <Pencil />
          </button>
        ) : null}
      </div>
    </article>
  );
}

function EditMessage({ message, onCancel, onSave }: { message: Message; onCancel: () => void; onSave: (text: string) => void }) {
  const [text, setText] = useState(message.text);
  const canSave = Boolean(text.trim() || message.files?.length);
  const save = () => {
    if (!canSave) return;
    onCancel();
    onSave(text);
  };
  return (
    <form
      className="message edit"
      onSubmit={(event) => {
        event.preventDefault();
        save();
      }}
    >
      <textarea
        autoFocus
        dir="auto"
        value={text}
        aria-label="Edit message"
        onFocus={(event) => event.target.setSelectionRange(text.length, text.length)}
        onChange={(event) => setText(event.target.value)}
        onKeyDown={(event) => {
          if (event.nativeEvent.isComposing) return;
          if (event.key === "Escape") onCancel();
          if (event.key === "Enter" && !event.shiftKey) {
            event.preventDefault();
            save();
          }
        }}
      />
      <div className="edit-buttons">
        <button type="button" className="button" onClick={onCancel}>Cancel</button>
        <button type="submit" className="button primary" disabled={!canSave}>Send</button>
      </div>
    </form>
  );
}

function Reply({ chatId, message, last, busy }: MessageRowProps) {
  const streaming = message.status === "streaming";
  const retry = () => retryReply(chatId, message.id);

  return (
    <article className="message reply" data-last={last || undefined} aria-label="Almail AI" aria-busy={streaming}>
      {message.text ? (
        <Suspense fallback={<div className="markdown plain" dir="auto">{message.text}</div>}>
          <Markdown text={message.text} />
        </Suspense>
      ) : null}
      {streaming && !message.text ? (
        <p className="waiting">{message.tools?.[0] ? TOOLS[message.tools[0]].busy : "Thinking"}</p>
      ) : null}
      {message.status === "stopped" ? <p className="stopped">You stopped this reply.</p> : null}
      {message.status === "error" ? (
        <div className="error" role="alert">
          <p>{message.error}</p>
          {!busy ? <button className="button" onClick={retry}>Try again</button> : null}
        </div>
      ) : null}
      {!streaming ? (
        <div className="actions">
          {message.text ? <CopyButton text={message.text} /> : null}
          {message.text && canSpeak ? <ReadAloudButton text={message.text} /> : null}
          {!busy && message.status !== "error" ? (
            <button className="icon-button small" onClick={retry} aria-label="Try again" title="Try again">
              <RotateCcw />
            </button>
          ) : null}
        </div>
      ) : null}
    </article>
  );
}

function CopyButton({ text }: { text: string }) {
  const [copied, copy] = useCopy();
  return (
    <button className="icon-button small" onClick={() => copy(text)} aria-label={copied ? "Copied" : "Copy"} title="Copy">
      {copied ? <Check /> : <Copy />}
    </button>
  );
}

function ReadAloudButton({ text }: { text: string }) {
  const [speaking, setSpeaking] = useState(false);
  const speakingRef = useRef(false);
  speakingRef.current = speaking;

  useEffect(() => () => {
    if (speakingRef.current) speechSynthesis.cancel();
  }, []);

  const toggle = () => {
    if (speaking) speechSynthesis.cancel();
    else speak(text, () => setSpeaking(false));
    setSpeaking(!speaking);
  };
  const label = speaking ? "Stop reading" : "Read aloud";
  return (
    <button className="icon-button small" onClick={toggle} aria-label={label} title={label}>
      {speaking ? <Square /> : <Volume2 />}
    </button>
  );
}
