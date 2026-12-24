import { X } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { deleteAllChats, useChats } from "../store/chats";
import { type Backdrop, type Theme, useSettings } from "../store/settings";
import { showToast } from "../store/toast";

const THEMES: { id: Theme; label: string }[] = [
  { id: "system", label: "Auto" },
  { id: "light", label: "Light" },
  { id: "dark", label: "Dark" },
];

const BACKGROUNDS: { id: Backdrop; label: string }[] = [
  { id: "aurora", label: "Aurora" },
  { id: "waves", label: "Waves" },
  { id: "stars", label: "Stars" },
  { id: "off", label: "Off" },
];

export function SettingsDialog({ open, onClose }: { open: boolean; onClose: () => void }) {
  const ref = useRef<HTMLDialogElement>(null);
  const { theme, background, instructions, set } = useSettings();
  const hasChats = useChats((state) => Object.keys(state.chats).length > 0);
  const [confirming, setConfirming] = useState(false);

  useEffect(() => {
    if (open) ref.current?.showModal();
    else ref.current?.close();
    setConfirming(false);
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
          <h2 id="settings-title">Settings</h2>
          <button className="icon-button" onClick={onClose} aria-label="Close settings">
            <X />
          </button>
        </header>

        <Choice label="Theme" options={THEMES} value={theme} onChange={(theme) => set({ theme })} />
        <Choice label="Background" options={BACKGROUNDS} value={background} onChange={(background) => set({ background })} />

        <div className="setting">
          <label htmlFor="instructions">Instructions</label>
          <p id="instructions-help">Tell Almail AI about you, or how you'd like it to reply. Used in every chat.</p>
          <textarea
            id="instructions"
            aria-describedby="instructions-help"
            rows={4}
            maxLength={2000}
            dir="auto"
            value={instructions}
            placeholder="For example: I run a small shop. Keep answers short."
            onChange={(event) => set({ instructions: event.target.value })}
          />
        </div>

        <div className="setting row">
          <div>
            <strong>Chats</strong>
            <p>{confirming ? "This can't be undone." : "Saved only in this browser."}</p>
          </div>
          {confirming ? (
            <div className="edit-buttons">
              <button className="button" onClick={() => setConfirming(false)}>Cancel</button>
              <button
                className="button danger"
                onClick={() => {
                  deleteAllChats();
                  onClose();
                  showToast("All chats deleted");
                }}
              >
                Delete all
              </button>
            </div>
          ) : (
            <button className="button" disabled={!hasChats} onClick={() => setConfirming(true)}>Delete all chats</button>
          )}
        </div>
      </div>
    </dialog>
  );
}

interface ChoiceProps<T extends string> {
  label: string;
  options: { id: T; label: string }[];
  value: T;
  onChange: (value: T) => void;
}

function Choice<T extends string>({ label, options, value, onChange }: ChoiceProps<T>) {
  return (
    <fieldset className="setting row">
      <legend>{label}</legend>
      <div className="segments">
        {options.map((option) => (
          <label key={option.id}>
            <input type="radio" name={label} checked={value === option.id} onChange={() => onChange(option.id)} />
            <span>{option.label}</span>
          </label>
        ))}
      </div>
    </fieldset>
  );
}
