import { X } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { deleteAllChats, useChats } from "../store/chats";
import { type Theme, useSettings } from "../store/settings";
import { showToast } from "../store/toast";

const THEMES: { id: Theme; label: string }[] = [
  { id: "system", label: "Auto" },
  { id: "light", label: "Light" },
  { id: "dark", label: "Dark" },
];

export function SettingsDialog({ open, onClose }: { open: boolean; onClose: () => void }) {
  const ref = useRef<HTMLDialogElement>(null);
  const { theme, instructions, set } = useSettings();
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

        <fieldset className="setting row">
          <legend>Theme</legend>
          <div className="segments">
            {THEMES.map(({ id, label }) => (
              <label key={id}>
                <input type="radio" name="theme" checked={theme === id} onChange={() => set({ theme: id })} />
                <span>{label}</span>
              </label>
            ))}
          </div>
        </fieldset>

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
