import { create } from "zustand";
import { persist } from "zustand/middleware";
import type { Scene } from "../lib/scenes";

export type Theme = "system" | "light" | "dark";
export type Backdrop = Scene | "off";
export type Language = "auto" | "en" | "ar";

interface Choices {
  language: Language;
  theme: Theme;
  background: Backdrop;
  /** Sent with every message, so replies fit the user. */
  instructions: string;
  /** The language last used for voice typing, such as "ar". */
  voice: string | null;
  sidebarOpen: boolean;
}

interface Settings extends Choices {
  set: (patch: Partial<Choices>) => void;
}

export const useSettings = create<Settings>()(
  persist(
    (set) => ({
      language: "auto",
      theme: "dark",
      background: "aurora",
      instructions: "",
      voice: null,
      sidebarOpen: true,
      set,
    }),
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

export function currentLanguage(): "en" | "ar" {
  const { language } = useSettings.getState();
  if (language !== "auto") return language;
  return navigator.language.toLowerCase().startsWith("ar") ? "ar" : "en";
}

const systemDark = matchMedia("(prefers-color-scheme: dark)");

/** The same rules run in index.html before the first paint. */
function applyToPage() {
  const { theme } = useSettings.getState();
  const dark = theme === "dark" || (theme === "system" && systemDark.matches);
  const root = document.documentElement;
  root.dataset.theme = dark ? "dark" : "light";
  root.lang = currentLanguage();
  root.dir = root.lang === "ar" ? "rtl" : "ltr";
  document.querySelector('meta[name="theme-color"]')?.setAttribute("content", dark ? "#07080b" : "#ffffff");
}

applyToPage();
useSettings.subscribe(applyToPage);
systemDark.addEventListener("change", applyToPage);
