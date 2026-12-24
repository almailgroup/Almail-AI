import { ArrowUp, FileText, Mic, Paperclip, Plus, Square, X } from "lucide-react";
import { type Ref, useEffect, useImperativeHandle, useLayoutEffect, useRef, useState } from "react";
import { ACCEPT, readFile } from "../lib/files";
import { canDictate, dictate } from "../lib/speech";
import { TOOL_IDS, TOOLS } from "../lib/tools";
import type { Tool } from "../lib/types";
import type { Draft } from "../store/chats";
import { showToast } from "../store/toast";
import { Menu } from "./Menu";

export interface ComposerHandle {
  fill: (text: string) => void;
}

interface ComposerProps {
  ref?: Ref<ComposerHandle>;
  /** Each chat keeps its own unsent message. */
  draftKey: string;
  busy: boolean;
  onSend: (draft: Draft) => void;
  onStop: () => void;
}

const EMPTY: Draft = { text: "", files: [], tools: [] };
const MAX_FILES = 10;
const drafts = new Map<string, Draft>();

export function Composer({ ref, draftKey, busy, onSend, onStop }: ComposerProps) {
  const [draft, setDraft] = useState(() => drafts.get(draftKey) ?? EMPTY);
  const [dragging, setDragging] = useState(false);
  const [listening, setListening] = useState(false);
  const textRef = useRef<HTMLTextAreaElement>(null);
  const fileRef = useRef<HTMLInputElement>(null);
  const stopListening = useRef<(() => void) | null>(null);

  const update = (patch: Partial<Draft>) => setDraft((current) => ({ ...current, ...patch }));
  const canSend = Boolean(draft.text.trim() || draft.files.length) && !busy;

  useEffect(() => {
    drafts.set(draftKey, draft);
  }, [draftKey, draft]);

  // Grow with the text. The stylesheet sets the limit.
  useLayoutEffect(() => {
    const box = textRef.current!;
    box.style.height = "auto";
    box.style.height = `${box.scrollHeight}px`;
  }, [draft.text]);

  useEffect(() => {
    // On touch screens this would pop the keyboard up over the chat.
    if (matchMedia("(hover: hover)").matches) textRef.current?.focus();
    return () => stopListening.current?.();
  }, []);

  useImperativeHandle(ref, () => ({
    fill: (text) => {
      update({ text });
      requestAnimationFrame(() => {
        textRef.current?.focus();
        textRef.current?.setSelectionRange(text.length, text.length);
      });
    },
  }));

  const addFiles = async (files: File[]) => {
    const results = await Promise.allSettled(files.map(readFile));
    const added = results.flatMap((result) => (result.status === "fulfilled" ? [result.value] : []));
    const failed = results.find((result) => result.status === "rejected");
    if (failed) showToast((failed.reason as Error).message);
    if (draft.files.length + added.length > MAX_FILES) showToast(`You can attach up to ${MAX_FILES} files.`);
    setDraft((current) => ({ ...current, files: [...current.files, ...added].slice(0, MAX_FILES) }));
    textRef.current?.focus();
  };

  const toggleTool = (tool: Tool) =>
    update({ tools: draft.tools.includes(tool) ? draft.tools.filter((item) => item !== tool) : [...draft.tools, tool] });

  const toggleMic = () => {
    if (listening) return stopListening.current?.();
    const before = draft.text && !/\s$/.test(draft.text) ? `${draft.text} ` : draft.text;
    setListening(true);
    stopListening.current = dictate(
      (text) => update({ text: before + text }),
      (error) => {
        stopListening.current = null;
        setListening(false);
        if (error) showToast(error);
      },
    );
  };

  const send = () => {
    if (!canSend) return;
    stopListening.current?.();
    setDraft(EMPTY);
    drafts.delete(draftKey);
    onSend(draft);
  };

  return (
    <form
      className="composer"
      data-dragging={dragging || undefined}
      onSubmit={(event) => {
        event.preventDefault();
        send();
      }}
      onDragOver={(event) => {
        if (!event.dataTransfer.types.includes("Files")) return;
        event.preventDefault();
        setDragging(true);
      }}
      onDragLeave={(event) => {
        if (!event.currentTarget.contains(event.relatedTarget as Node | null)) setDragging(false);
      }}
      onDrop={(event) => {
        if (!event.dataTransfer.files.length) return;
        event.preventDefault();
        setDragging(false);
        void addFiles([...event.dataTransfer.files]);
      }}
    >
      {draft.files.length ? (
        <ul className="files">
          {draft.files.map((file) => (
            <li key={file.id} className="file" data-kind={file.kind}>
              {file.kind === "image" ? <img src={file.data} alt={file.name} /> : <><FileText /><span>{file.name}</span></>}
              <button
                type="button"
                className="file-remove"
                aria-label={`Remove ${file.name}`}
                onClick={() => update({ files: draft.files.filter((item) => item.id !== file.id) })}
              >
                <X />
              </button>
            </li>
          ))}
        </ul>
      ) : null}

      <textarea
        id="message"
        ref={textRef}
        rows={1}
        dir="auto"
        value={draft.text}
        placeholder={dragging ? "Drop files to attach them" : listening ? "Listening…" : "Ask anything"}
        aria-label="Message"
        onChange={(event) => update({ text: event.target.value })}
        onKeyDown={(event) => {
          if (event.nativeEvent.isComposing) return;
          if (event.key === "Enter" && !event.shiftKey) {
            event.preventDefault();
            send();
          } else if (event.key === "Escape" && busy) onStop();
        }}
        onPaste={(event) => {
          if (!event.clipboardData.files.length) return;
          event.preventDefault();
          void addFiles([...event.clipboardData.files]);
        }}
      />

      <div className="composer-bar">
        <Menu
          label="Add files and tools"
          trigger={<Plus />}
          items={[
            { label: "Add photos and files", icon: Paperclip, run: () => fileRef.current?.click() },
            ...TOOL_IDS.map((tool) => ({
              label: TOOLS[tool].label,
              icon: TOOLS[tool].icon,
              checked: draft.tools.includes(tool),
              run: () => toggleTool(tool),
            })),
          ]}
        />
        <div className="chips">
          {draft.tools.map((tool) => {
            const { label, icon: Icon } = TOOLS[tool];
            return (
              <button key={tool} type="button" className="chip" onClick={() => toggleTool(tool)} aria-label={`Turn off ${label}`}>
                <Icon />
                <span>{label}</span>
                <X />
              </button>
            );
          })}
        </div>
        {canDictate ? (
          <button
            type="button"
            className="icon-button"
            data-on={listening || undefined}
            aria-pressed={listening}
            aria-label="Voice typing"
            onClick={toggleMic}
          >
            <Mic />
          </button>
        ) : null}
        {busy ? (
          <button type="button" className="send" onClick={onStop} aria-label="Stop reply">
            <Square className="stop-icon" />
          </button>
        ) : (
          <button type="submit" className="send" disabled={!canSend} aria-label="Send message">
            <ArrowUp />
          </button>
        )}
      </div>

      <input
        ref={fileRef}
        type="file"
        accept={ACCEPT}
        multiple
        hidden
        onChange={(event) => {
          void addFiles([...(event.target.files ?? [])]);
          event.target.value = "";
        }}
      />
    </form>
  );
}
