import { Download, FileText, X } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { useText } from "../i18n";
import type { Attachment } from "../lib/types";

interface FileListProps {
  files: Attachment[];
  /** Adds a button to take each file off. */
  onRemove?: (id: string) => void;
}

/** Attachments, which open when pressed. */
export function FileList({ files, onRemove }: FileListProps) {
  const t = useText();
  const [open, setOpen] = useState<Attachment | null>(null);
  if (!files.length) return null;

  return (
    <>
      <ul className="files">
        {files.map((file) => (
          <li key={file.id} className="file" data-kind={file.kind}>
            <button
              type="button"
              className="file-open"
              aria-label={t.openFile(file.name)}
              onClick={() => (file.kind === "pdf" ? openPdf(file) : setOpen(file))}
            >
              {file.kind === "image" ? <img src={file.data} alt="" /> : <><FileText /><span dir="auto">{file.name}</span></>}
            </button>
            {onRemove ? (
              <button type="button" className="file-remove" aria-label={t.removeFile(file.name)} onClick={() => onRemove(file.id)}>
                <X />
              </button>
            ) : null}
          </li>
        ))}
      </ul>
      {open ? <Viewer file={open} onClose={() => setOpen(null)} /> : null}
    </>
  );
}

function Viewer({ file, onClose }: { file: Attachment; onClose: () => void }) {
  const t = useText();
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => ref.current?.showModal(), []);

  return (
    <dialog
      ref={ref}
      className="dialog viewer"
      aria-label={file.name}
      onClose={onClose}
      onClick={(event) => event.target === ref.current && ref.current.close()}
    >
      <div className="viewer-body">
        <header>
          <h2 dir="auto">{file.name}</h2>
          {file.kind === "image" ? (
            <a className="icon-button" href={file.data} download={file.name} aria-label={t.download} title={t.download}>
              <Download />
            </a>
          ) : null}
          <button type="button" className="icon-button" onClick={() => ref.current?.close()} aria-label={t.close}>
            <X />
          </button>
        </header>
        {file.kind === "image" ? <img src={file.data} alt={file.name} /> : <pre dir="auto" tabIndex={0}>{file.data}</pre>}
      </div>
    </dialog>
  );
}

/** Browsers show PDFs well themselves, in a new tab. */
function openPdf(file: Attachment) {
  const bytes = Uint8Array.from(atob(file.data.slice(file.data.indexOf(",") + 1)), (letter) => letter.charCodeAt(0));
  const url = URL.createObjectURL(new Blob([bytes], { type: "application/pdf" }));
  window.open(url, "_blank", "noopener");
  setTimeout(() => URL.revokeObjectURL(url), 60_000);
}
