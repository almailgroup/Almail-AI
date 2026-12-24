import { Check, ChevronLeft, ChevronRight, Copy, Pencil, RotateCcw, Square, Volume2 } from "lucide-react";
import { lazy, memo, Suspense, useEffect, useRef, useState } from "react";
import { useText } from "../i18n";
import { toHtml, toPlain } from "../lib/copy";
import { canSpeak, speak } from "../lib/speech";
import { TOOL_ICONS } from "../lib/tools";
import type { Message } from "../lib/types";
import { useCopy } from "../lib/useCopy";
import { editMessage, retryReply, switchVersion } from "../store/chats";
import { FileList } from "./FileList";

// Highlighting and math are heavy, so they load after the app is on screen.
export const loadMarkdown = () => import("./Markdown");
const Markdown = lazy(loadMarkdown);
setTimeout(loadMarkdown, 1500);

interface MessageRowProps {
  chatId: string;
  message: Message;
  last: boolean;
  /** A reply is being written, so nothing earlier can be changed. */
  busy: boolean;
  /** Which version this is, out of how many. */
  version: number;
  versions: number;
}

export const MessageRow = memo(function MessageRow(props: MessageRowProps) {
  return props.message.role === "user" ? <UserMessage {...props} /> : <Reply {...props} />;
});

function UserMessage(props: MessageRowProps) {
  const { message, busy } = props;
  const t = useText();
  const [editing, setEditing] = useState(false);
  const [copied, copy] = useCopy();

  if (editing) return <EditMessage {...props} onClose={() => setEditing(false)} />;

  return (
    <article id={message.id} className="message user" aria-label={t.you}>
      <FileList files={message.files ?? []} />
      {message.text ? <div className="bubble" dir="auto">{message.text}</div> : null}
      {message.tools?.map((tool) => {
        const Icon = TOOL_ICONS[tool];
        return <p key={tool} className="used-tool"><Icon />{t.tools[tool]}</p>;
      })}
      <div className="actions" data-versions={props.versions > 1 || undefined}>
        <Versions {...props} />
        {message.text ? <CopyButton copied={copied} onClick={() => copy(message.text)} /> : null}
        {!busy ? (
          <button className="icon-button small" onClick={() => setEditing(true)} aria-label={t.editMessage} title={t.edit}>
            <Pencil />
          </button>
        ) : null}
      </div>
    </article>
  );
}

function EditMessage({ chatId, message, busy, onClose }: MessageRowProps & { onClose: () => void }) {
  const t = useText();
  const [text, setText] = useState(message.text);
  const [files, setFiles] = useState(message.files ?? []);
  const canSave = Boolean(text.trim() || files.length) && !busy;
  const save = () => {
    if (!canSave) return;
    onClose();
    editMessage(chatId, message.id, text, files);
  };
  return (
    <form
      className="message edit"
      onSubmit={(event) => {
        event.preventDefault();
        save();
      }}
    >
      <FileList files={files} onRemove={(id) => setFiles(files.filter((file) => file.id !== id))} />
      <textarea
        autoFocus
        dir="auto"
        value={text}
        aria-label={t.editMessage}
        onFocus={(event) => event.target.setSelectionRange(text.length, text.length)}
        onChange={(event) => setText(event.target.value)}
        onKeyDown={(event) => {
          if (event.nativeEvent.isComposing) return;
          if (event.key === "Escape") {
            event.stopPropagation();
            onClose();
          }
          if (event.key === "Enter" && !event.shiftKey) {
            event.preventDefault();
            save();
          }
        }}
      />
      <div className="edit-buttons">
        <button type="button" className="button" onClick={onClose}>{t.cancel}</button>
        <button type="submit" className="button primary" disabled={!canSave}>{t.send}</button>
      </div>
    </form>
  );
}

function Reply(props: MessageRowProps) {
  const { chatId, message, last, busy } = props;
  const t = useText();
  const ref = useRef<HTMLElement>(null);
  const [copied, copy] = useCopy();
  const streaming = message.status === "streaming";
  const retry = () => retryReply(chatId, message.id);
  const copyReply = () => {
    const shown = ref.current!.querySelector(".markdown")!;
    void copy(toPlain(shown), toHtml(shown));
  };

  return (
    <article ref={ref} id={message.id} className="message reply" data-last={last || undefined} aria-label="Almail AI" aria-busy={streaming}>
      {message.text ? (
        <Suspense fallback={<div className="markdown plain" dir="auto">{message.text}</div>}>
          <Markdown text={message.text} />
        </Suspense>
      ) : null}
      {streaming && !message.text ? <p className="waiting">{t.thinking}</p> : null}
      {message.status === "stopped" ? <p className="stopped">{t.stopped}</p> : null}
      {message.status === "away" ? <p className="stopped">{t.away}</p> : null}
      {message.status === "error" ? (
        <div className="error" role="alert">
          <p>{t.problems[message.error ?? "failed"] ?? t.problems.failed}</p>
          {!busy ? <button className="button" onClick={retry}>{t.tryAgain}</button> : null}
        </div>
      ) : null}
      {!streaming ? (
        <div className="actions" data-versions={props.versions > 1 || undefined}>
          <Versions {...props} />
          {message.text ? <CopyButton copied={copied} onClick={copyReply} /> : null}
          {message.text && canSpeak ? <ReadAloudButton text={message.text} /> : null}
          {!busy && message.status !== "error" ? (
            <button className="icon-button small" onClick={retry} aria-label={t.tryAgain} title={t.tryAgain}>
              <RotateCcw />
            </button>
          ) : null}
        </div>
      ) : null}
    </article>
  );
}

function Versions({ chatId, message, version, versions }: MessageRowProps) {
  const t = useText();
  if (versions < 2) return null;
  return (
    <div className="versions" role="group" aria-label={t.version(version, versions)}>
      <button className="icon-button small" disabled={version === 1} onClick={() => switchVersion(chatId, message.id, -1)} aria-label={t.previousVersion}>
        <ChevronLeft className="flips" />
      </button>
      <span aria-hidden="true">{version}/{versions}</span>
      <button className="icon-button small" disabled={version === versions} onClick={() => switchVersion(chatId, message.id, 1)} aria-label={t.nextVersion}>
        <ChevronRight className="flips" />
      </button>
    </div>
  );
}

function CopyButton({ copied, onClick }: { copied: boolean; onClick: () => void }) {
  const t = useText();
  return (
    <button className="icon-button small" onClick={onClick} aria-label={copied ? t.copied : t.copy} title={t.copy}>
      {copied ? <Check /> : <Copy />}
    </button>
  );
}

function ReadAloudButton({ text }: { text: string }) {
  const t = useText();
  const [speaking, setSpeaking] = useState(false);
  const speakingRef = useRef(false);
  speakingRef.current = speaking;

  useEffect(() => () => {
    if (speakingRef.current) speechSynthesis.cancel();
  }, []);

  const toggle = () => {
    if (speaking) speechSynthesis.cancel();
    setSpeaking(!speaking && speak(text, () => setSpeaking(false)));
  };
  const label = speaking ? t.stopReading : t.readAloud;
  return (
    <button className="icon-button small" onClick={toggle} aria-label={label} title={label}>
      {speaking ? <Square /> : <Volume2 />}
    </button>
  );
}
