import { Check, ChevronLeft, ChevronRight, Copy, Pencil, RotateCcw, Square, Volume2 } from "lucide-react";
import { lazy, memo, Suspense, useEffect, useRef, useState } from "react";
import { useText } from "../i18n";
import { duration, timeOfDay } from "../lib/chats";
import { toHtml, toPlain } from "../lib/copy";
import { canSpeak, speak } from "../lib/speech";
import { TOOL_ICONS } from "../lib/tools";
import { canContinue } from "../lib/tree";
import type { Message } from "../lib/types";
import { useCopy } from "../lib/useCopy";
import { useNow } from "../lib/useNow";
import { continueReply, editMessage, retryReply, switchVersion, useChats } from "../store/chats";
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
  const resumable = last && canContinue(message);
  // The error box has its own button, unless that one says Continue.
  const boxRetries = message.status === "error" && !resumable;
  const retry = () => retryReply(chatId, message.id);
  const resume = () => void continueReply(chatId, message.id);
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
      {streaming ? <Waiting chatId={chatId} longer={message.tools?.includes("think")} /> : null}
      {message.status === "stopped" ? <p className="stopped">{t.stopped}</p> : null}
      {message.status === "interrupted" ? (
        <div className="error" data-mild>
          <p>{t.interrupted}</p>
          {!busy ? <button className="button" onClick={resumable ? resume : retry}>{resumable ? t.continue : t.tryAgain}</button> : null}
        </div>
      ) : null}
      {message.status === "away" ? <p className="stopped">{t.away}</p> : null}
      {message.status === "error" ? (
        <Problem message={message} button={busy ? undefined : resumable ? t.continue : t.tryAgain} onClick={resumable ? resume : retry} />
      ) : null}
      {!streaming ? (
        <div className="actions" data-versions={props.versions > 1 || undefined}>
          <Versions {...props} />
          {message.text ? <CopyButton copied={copied} onClick={copyReply} /> : null}
          {message.text && canSpeak ? <ReadAloudButton text={message.text} /> : null}
          {!busy && !boxRetries && !(message.status === "interrupted" && !resumable) ? (
            <button className="icon-button small" onClick={retry} aria-label={t.tryAgain} title={t.tryAgain}>
              <RotateCcw />
            </button>
          ) : null}
        </div>
      ) : null}
    </article>
  );
}

/** Shown until the next words arrive. After a few seconds it counts, so a long wait doesn't look stuck. */
function Waiting({ chatId, longer }: { chatId: string; longer?: boolean }) {
  const t = useText();
  const progress = useChats((state) => state.progress[chatId]);
  const now = useNow(Boolean(progress));
  if (!progress) return null;
  const seconds = Math.floor((now - progress.since) / 1000);
  const label = longer && progress.state !== "calculating" && progress.state !== "searching" ? t.thinkingLonger : t.progress[progress.state] ?? t.progress.waiting;
  return (
    <p className="waiting">
      <span>{label}</span>
      {seconds >= 5 ? <span aria-hidden="true"> · {duration(seconds)}</span> : null}
    </p>
  );
}

function Problem({ message, button, onClick }: { message: Message; button?: string; onClick: () => void }) {
  const t = useText();
  const { error = "failed", retryAt = 0 } = message;
  const now = useNow(retryAt > Date.now());
  const left = Math.ceil((retryAt - now) / 1000);
  const isLimit = error === "limit" || error === "daily" || error === "quota";
  const when = left > 90 ? t.tryAgainAt(timeOfDay(retryAt), new Date(retryAt).getDate() !== new Date(now).getDate()) : left > 0 ? t.tryAgainIn(duration(left)) : retryAt ? "" : t.tryAgainLater;
  return (
    <div className="error">
      {/* Only the first part is read out, or it would be read again every second. */}
      <p>
        <span role="alert">{t.problems[error] ?? t.problems.failed}</span>
        {isLimit && when ? <span> {when}</span> : null}
      </p>
      {button ? <button className="button" disabled={left > 0} onClick={onClick}>{button}</button> : null}
    </div>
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
