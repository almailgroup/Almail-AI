import { X } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { useConnection } from "../api/chat";
import { useText } from "../i18n";
import { fromBackup, toBackup } from "../lib/backup";
import { download } from "../lib/files";
import { canDictate } from "../lib/speech";
import { deleteAllChats, restoreChats, useChats } from "../store/chats";
import { useSettings } from "../store/settings";
import { showToast } from "../store/toast";
import { Toast } from "./Toast";

/** `open` says where to start: at the top, or at the privacy note. */
export function SettingsDialog({ open, onClose }: { open: "top" | "privacy" | null; onClose: () => void }) {
  const t = useText();
  const ref = useRef<HTMLDialogElement>(null);
  const { language, theme, background, instructions, set } = useSettings();
  const live = useConnection((state) => state.live);

  useEffect(() => {
    if (open) ref.current?.showModal();
    else ref.current?.close();
    if (open === "privacy") document.getElementById("privacy")?.scrollIntoView();
  }, [open]);

  return (
    <dialog
      ref={ref}
      className="dialog"
      aria-labelledby="settings-title"
      onClose={onClose}
      onClick={(event) => event.target === ref.current && onClose()}
    >
      <div className="dialog-body">
        <header>
          <h2 id="settings-title">{t.settings}</h2>
          <button className="icon-button" onClick={onClose} aria-label={t.close}>
            <X />
          </button>
        </header>

        <Choice
          name="language"
          label={t.language}
          options={{ auto: t.languageAuto, en: "English", ar: "العربية" }}
          value={language}
          onChange={(language) => set({ language })}
        />
        <Choice name="theme" label={t.theme} options={t.themes} value={theme} onChange={(theme) => set({ theme })} />
        <Choice name="background" label={t.background} options={t.backgrounds} value={background} onChange={(background) => set({ background })} />

        <div className="setting">
          <label htmlFor="instructions">{t.instructions}</label>
          <p id="instructions-help">{t.instructionsHelp}</p>
          <textarea
            id="instructions"
            aria-describedby="instructions-help"
            rows={3}
            maxLength={2000}
            dir={instructions ? "auto" : undefined}
            value={instructions}
            placeholder={t.instructionsExample}
            onChange={(event) => set({ instructions: event.target.value })}
          />
        </div>

        {open ? <SavedChats onDeleted={onClose} /> : null}

        <div className="setting" id="privacy">
          <strong>{t.privacy}</strong>
          <p>
            {live ? t.privacyLive : t.privacyPreview} {canDictate ? t.privacyVoice : null} {t.adultsOnly}
          </p>
        </div>
      </div>
      {/* An open dialog covers the rest of the page, so messages have to show inside it. */}
      {open ? <Toast /> : null}
    </dialog>
  );
}

function SavedChats({ onDeleted }: { onDeleted: () => void }) {
  const t = useText();
  const hasChats = useChats((state) => Object.values(state.chats).some((chat) => !chat.temporary));
  const [confirming, setConfirming] = useState(false);
  const fileRef = useRef<HTMLInputElement>(null);

  const backUp = () => {
    const today = new Date().toLocaleDateString("sv"); // Sweden writes dates as 2026-01-31.
    download(`almail-ai-backup-${today}.json`, toBackup(Object.values(useChats.getState().chats)), "application/json");
  };

  const restore = async (file: File) => {
    let chats;
    try {
      chats = fromBackup(await file.text());
    } catch {
      return showToast(t.notABackup);
    }
    await restoreChats(chats);
    showToast(t.restored(chats.length));
  };

  if (confirming) {
    return (
      <div className="setting">
        <strong>{t.chats}</strong>
        <p>{t.deleteAllSure}</p>
        <div className="setting-buttons">
          <button className="button" autoFocus onClick={() => setConfirming(false)}>{t.cancel}</button>
          <button
            className="button danger"
            onClick={() => {
              deleteAllChats();
              onDeleted();
              showToast(t.allDeleted);
            }}
          >
            {t.deleteAll}
          </button>
        </div>
      </div>
    );
  }

  return (
    <div className="setting">
      <strong>{t.chats}</strong>
      <p>{t.savedHere}</p>
      <div className="setting-buttons">
        <button className="button" disabled={!hasChats} onClick={backUp}>{t.backUp}</button>
        <button className="button" onClick={() => fileRef.current?.click()}>{t.restore}</button>
        <button className="button" disabled={!hasChats} onClick={() => setConfirming(true)}>{t.deleteAll}</button>
      </div>
      <input
        ref={fileRef}
        type="file"
        accept=".json,application/json"
        hidden
        onChange={(event) => {
          const file = event.target.files?.[0];
          if (file) void restore(file);
          event.target.value = "";
        }}
      />
    </div>
  );
}

interface ChoiceProps<T extends string> {
  name: string;
  label: string;
  options: Record<T, string>;
  value: T;
  onChange: (value: T) => void;
}

function Choice<T extends string>({ name, label, options, value, onChange }: ChoiceProps<T>) {
  return (
    <fieldset className="setting row">
      <legend>{label}</legend>
      <div className="segments">
        {(Object.entries(options) as [T, string][]).map(([id, label]) => (
          <label key={id}>
            <input type="radio" name={name} checked={value === id} onChange={() => onChange(id)} />
            <span>{label}</span>
          </label>
        ))}
      </div>
    </fieldset>
  );
}
