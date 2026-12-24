import { create } from "zustand";
import { persist } from "zustand/middleware";

export type Theme = "system" | "light" | "dark";

interface Settings {
  theme: Theme;
  /** Sent with every message, so replies fit the user. */
  instructions: string;
  sidebarOpen: boolean;
  set: (patch: Partial<Pick<Settings, "theme" | "instructions" | "sidebarOpen">>) => void;
}

export const useSettings = create<Settings>()(
  persist(
    (set) => ({ theme: "system", instructions: "", sidebarOpen: true, set }),
    { name: "almail:settings" },
  ),
);

const systemDark = matchMedia("(prefers-color-scheme: dark)");

function applyTheme() {
  const { theme } = useSettings.getState();
  const dark = theme === "dark" || (theme === "system" && systemDark.matches);
  document.documentElement.dataset.theme = dark ? "dark" : "light";
  document.querySelector('meta[name="theme-color"]')?.setAttribute("content", dark ? "#131313" : "#ffffff");
}

applyTheme();
useSettings.subscribe(applyTheme);
systemDark.addEventListener("change", applyTheme);
