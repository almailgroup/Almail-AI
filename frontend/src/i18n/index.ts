import { currentLanguage, useSettings } from "../store/settings";
import { ar } from "./ar";
import { en, type Text } from "./en";

const TEXT: Record<"en" | "ar", Text> = { en, ar };

/** The interface text in the chosen language, for components. */
export function useText() {
  useSettings((state) => state.language);
  return TEXT[currentLanguage()];
}

/** The same, outside components. */
export const text = () => TEXT[currentLanguage()];

export const allText = Object.values(TEXT);
