import { create } from "zustand";

interface Toast {
  text: string;
  action?: { label: string; run: () => void };
}

export const useToast = create<{ toast: Toast | null }>(() => ({ toast: null }));

let timer: ReturnType<typeof setTimeout>;

export function showToast(text: string, action?: Toast["action"]) {
  clearTimeout(timer);
  useToast.setState({ toast: { text, action } });
  timer = setTimeout(hideToast, (action ? 7000 : 4000) + 2000 * (text.split("\n").length - 1));
}

export function hideToast() {
  useToast.setState({ toast: null });
}
