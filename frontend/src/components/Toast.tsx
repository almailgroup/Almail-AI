import { hideToast, useToast } from "../store/toast";

export function Toast() {
  const toast = useToast((state) => state.toast);
  return (
    <div className="toast-area" role="status">
      {toast ? (
        <div className="toast">
          <span>{toast.text}</span>
          {toast.action ? (
            <button
              onClick={() => {
                toast.action?.run();
                hideToast();
              }}
            >
              {toast.action.label}
            </button>
          ) : null}
        </div>
      ) : null}
    </div>
  );
}
