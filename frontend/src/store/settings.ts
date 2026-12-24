import { create } from "zustand";
import { persist } from "zustand/middleware";
import type { Scene } from "../lib/scenes";

export type Theme = "system" | "light" | "dark";
export type Backdrop = Scene | "off";

interface Settings {
  theme: Theme;
  background: Backdrop;
  /** Sent with every message, so replies fit the user. */
  instructions: string;
  sidebarOpen: boolean;
  set: (patch: Partial<Pick<Settings, "theme" | "background" | "instructions" | "sidebarOpen">>) => void;
}

export const useSettings = create<Settings>()(
  persist(
    (set) => ({ theme: "dark", background: "aurora", instructions: "", sidebarOpen: true, set }),
    {
      name: "almail:settings",
      version: 1,
      // Dark became the default in version 1; before that, "system" was.
      migrate: (saved) => {
        const settings = saved as Settings;
        return settings.theme === "system" ? { ...settings, theme: "dark" } : settings;
      },
    },
  ),
);

const systemDark = matchMedia("(prefers-color-scheme: dark)");

function applyTheme() {
  const { theme } = useSettings.getState();
  const dark = theme === "dark" || (theme === "system" && systemDark.matches);
  document.documentElement.dataset.theme = dark ? "dark" : "light";
  document.querySelector('meta[name="theme-color"]')?.setAttribute("content", dark ? "#07080b" : "#ffffff");
}

applyTheme();
useSettings.subscribe(applyTheme);
systemDark.addEventListener("change", applyTheme);
