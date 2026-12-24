import { ArrowUp, Mic, Paperclip, Plus, Square, X } from "lucide-react";
import { type Ref, useEffect, useImperativeHandle, useLayoutEffect, useRef, useState } from "react";
import { useText } from "../i18n";
import { ACCEPT, fits, MAX_FILES, readFile } from "../lib/files";
import { canDictate, dictate, type Dictation, languageName, nextVoiceLanguage, voiceLanguage } from "../lib/speech";
import { TOOL_ICONS, TOOLS } from "../lib/tools";
import type { Tool } from "../lib/types";
import { type Draft, EMPTY_DRAFT, readDraft, writeDraft } from "../store/drafts";
import { useSettings } from "../store/settings";
import { showToast } from "../store/toast";
import { FileList } from "./FileList";
import { Menu } from "./Menu";

export interface ComposerHandle {
  /** Puts words in front of whatever has been typed. */
  begin: (starter: string) => void;
}

interface ComposerProps {
  ref?: Ref<ComposerHandle>;
  /** Each chat keeps its own unsent message. */
  draftKey: string;
  /** False in temporary chats, where nothing is saved. */
  keepDraft: boolean;
  busy: boolean;
  onSend: (draft: Draft) => void;
  onStop: () => void;
}

export function Composer({ ref, draftKey, keepDraft, busy, onSend, onStop }: ComposerProps) {
  const t = useText();
  const [draft, setDraft] = useState(() => readDraft(draftKey));
  const [dragging, setDragging] = useState(false);
  const [reading, setReading] = useState(false);
  const [listening, setListening] = useState(false);
  const textRef = useRef<HTMLTextAreaElement>(null);
  const fileRef = useRef<HTMLInputElement>(null);
  const dictation = useRef<Dictation | null>(null);
  useSettings((state) => state.voice);

  // For work that finishes later, when the draft may have moved on.
  const latest = useRef(draft);
  latest.current = draft;
  const gone = useRef(false);

  const update = (patch: Partial<Draft>) => setDraft((current) => ({ ...current, ...patch }));
  const canSend = Boolean(draft.text.trim() || draft.files.length) && !busy && !reading;

  useEffect(() => writeDraft(draftKey, draft, keepDraft), [draftKey, draft, keepDraft]);

  // Grow with the text. The stylesheet sets the limit.
  useLayoutEffect(() => {
    const box = textRef.current!;
    box.style.height = "auto";
    box.style.height = `${box.scrollHeight}px`;
  }, [draft.text]);

  useEffect(() => {
    // On touch screens this would pop the keyboard up over the chat.
    if (matchMedia("(hover: hover)").matches) textRef.current?.focus();
    gone.current = false;
    return () => {
      gone.current = true;
      dictation.current?.cancel();
    };
  }, []);

  useImperativeHandle(ref, () => ({
    begin: (starter) => {
      // Pressing a second starter swaps it for the first.
      const old = t.starters.find((item) => latest.current.text.startsWith(item.text));
      const typed = latest.current.text.slice(old?.text.length ?? 0);
      update({ text: starter + typed });
      requestAnimationFrame(() => {
        const box = textRef.current;
        box?.focus();
        box?.setSelectionRange(box.value.length, box.value.length);
      });
    },
  }));

  const addFiles = async (picked: File[]) => {
    if (!picked.length) return;
    setReading(true);
    const results = await Promise.allSettled(picked.map(readFile));
    setReading(false);
    const files = [...latest.current.files];
    const problems = new Set<string>();
    for (const result of results) {
      if (result.status === "rejected") problems.add((result.reason as Error).message);
      else if (fits([...files, result.value])) files.push(result.value);
      else problems.add(t.files.tooMany);
    }
    if (problems.size) showToast([...problems].slice(0, 3).join("\n"));
    // A big photo can take a moment, and another chat may be open by then.
    if (gone.current) return writeDraft(draftKey, { ...readDraft(draftKey), files }, keepDraft);
    update({ files });
    textRef.current?.focus();
  };
  const addFilesRef = useRef(addFiles);
  addFilesRef.current = addFiles;

  // The whole page takes files. Otherwise a near miss would open the file and leave the app.
  useEffect(() => {
    const hasFiles = (event: DragEvent) => event.dataTransfer?.types.includes("Files");
    const blocked = () => Boolean(document.querySelector("dialog[open]"));
    const onOver = (event: DragEvent) => {
      if (!hasFiles(event)) return;
      event.preventDefault();
      setDragging(!blocked());
    };
    const onLeave = (event: DragEvent) => {
      if (!event.relatedTarget) setDragging(false);
    };
    const onDrop = (event: DragEvent) => {
      if (!hasFiles(event)) return;
      event.preventDefault();
      setDragging(false);
      if (!blocked()) void addFilesRef.current([...event.dataTransfer!.files].slice(0, MAX_FILES + 1));
    };
    window.addEventListener("dragover", onOver);
    window.addEventListener("dragleave", onLeave);
    window.addEventListener("drop", onDrop);
    return () => {
      window.removeEventListener("dragover", onOver);
      window.removeEventListener("dragleave", onLeave);
      window.removeEventListener("drop", onDrop);
    };
  }, []);

  const toggleTool = (tool: Tool) =>
    update({ tools: draft.tools.includes(tool) ? draft.tools.filter((item) => item !== tool) : [...draft.tools, tool] });

  const listen = () => {
    const typed = latest.current.text;
    const before = typed && !/\s$/.test(typed) ? `${typed} ` : typed;
    setListening(true);
    dictation.current = dictate(
      (words) => update({ text: before + words }),
      () => {
        dictation.current = null;
        setListening(false);
      },
    );
  };

  const changeVoice = () => {
    useSettings.getState().set({ voice: nextVoiceLanguage() });
    dictation.current?.cancel(listen);
  };

  const send = () => {
    if (!canSend) return;
    dictation.current?.cancel();
    dictation.current = null;
    setListening(false);
    setDraft(EMPTY_DRAFT);
    writeDraft(draftKey, EMPTY_DRAFT);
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
    >
      <FileList files={draft.files} onRemove={(id) => update({ files: draft.files.filter((file) => file.id !== id) })} />

      <textarea
        id="message"
        ref={textRef}
        rows={1}
        dir={draft.text ? "auto" : undefined}
        value={draft.text}
        placeholder={dragging ? t.dropFiles : listening ? t.listening : t.placeholder}
        aria-label={t.message}
        onChange={(event) => update({ text: event.target.value })}
        onKeyDown={(event) => {
          if (event.nativeEvent.isComposing) return;
          if (event.key === "Enter" && !event.shiftKey) {
            event.preventDefault();
            send();
          }
        }}
        onPaste={(event) => {
          // Excel and Word add a picture of what was copied. The words matter more.
          const { files } = event.clipboardData;
          if (!files.length || event.clipboardData.getData("text/plain").trim()) return;
          event.preventDefault();
          void addFiles([...files]);
        }}
      />

      <div className="composer-bar">
        <Menu
          label={t.addMenu}
          trigger={<Plus />}
          items={[
            { label: t.addFiles, icon: Paperclip, run: () => fileRef.current?.click() },
            ...TOOLS.map((tool) => ({
              label: t.tools[tool],
              icon: TOOL_ICONS[tool],
              checked: draft.tools.includes(tool),
              run: () => toggleTool(tool),
            })),
          ]}
        />
        <div className="chips">
          {draft.tools.map((tool) => {
            const Icon = TOOL_ICONS[tool];
            return (
              <button key={tool} type="button" className="chip" onClick={() => toggleTool(tool)} aria-label={t.turnOff(t.tools[tool])}>
                <Icon />
                <span>{t.tools[tool]}</span>
                <X />
              </button>
            );
          })}
        </div>
        {listening ? (
          <button type="button" className="chip" onClick={changeVoice} aria-label={t.voiceLanguage(languageName(voiceLanguage()))}>
            {languageName(voiceLanguage())}
          </button>
        ) : null}
        {canDictate ? (
          <button
            type="button"
            className="icon-button"
            data-on={listening || undefined}
            aria-pressed={listening}
            aria-label={t.voiceTyping}
            title={t.voiceTyping}
            onClick={() => (listening ? dictation.current?.stop() : listen())}
          >
            <Mic />
          </button>
        ) : null}
        {busy ? (
          <button type="button" className="send" onClick={onStop} aria-label={t.stopReply}>
            <Square className="stop-icon" />
          </button>
        ) : (
          <button type="submit" className="send" disabled={!canSend} aria-label={t.sendMessage}>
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
