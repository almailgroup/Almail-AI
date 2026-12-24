/** Voice typing and read aloud, both from the browser. */
import { text } from "../i18n";
import { currentLanguage, useSettings } from "../store/settings";
import { showToast } from "../store/toast";

interface Recognition {
  lang: string;
  continuous: boolean;
  interimResults: boolean;
  onresult: (event: { results: ArrayLike<ArrayLike<{ transcript: string }>> }) => void;
  onerror: (event: { error: string }) => void;
  onend: () => void;
  start(): void;
  abort(): void;
  stop(): void;
}

const RecognitionClass = ((window as any).SpeechRecognition ?? (window as any).webkitSpeechRecognition) as
  | (new () => Recognition)
  | undefined;

export const canDictate = Boolean(RecognitionClass);
export const canSpeak = "speechSynthesis" in window;
// Browsers load their voices only once somebody asks, and that takes a moment.
if (canSpeak) speechSynthesis.getVoices();

/* Languages ---------------------------------------------------------------- */

const REGIONS: Record<string, string> = { en: "en-US", ar: "ar-KW" };
const baseOf = (tag: string) => tag.split("-")[0]!.toLowerCase();

/** The browser's own regional form if it has one, such as "en-GB". */
function regional(language: string) {
  return navigator.languages.find((tag) => tag.includes("-") && baseOf(tag) === language) ?? REGIONS[language] ?? language;
}

export const voiceLanguage = () => useSettings.getState().voice ?? currentLanguage();

/** English, Arabic, and the browser's language if it's another one. */
export function nextVoiceLanguage() {
  const all = [...new Set(["en", "ar", baseOf(navigator.language)])];
  return all[(all.indexOf(voiceLanguage()) + 1) % all.length]!;
}

/** A language's name in that language. */
export const languageName = (language: string) => new Intl.DisplayNames([language], { type: "language" }).of(language) ?? language;

/* Voice typing ------------------------------------------------------------- */

export interface Dictation {
  /** Ends, and still delivers the last few words. */
  stop: () => void;
  /** Ends at once, and drops anything that arrives late. */
  cancel: (then?: () => void) => void;
}

/** Reports the whole transcript each time it changes. */
export function dictate(onText: (text: string) => void, onEnd: () => void): Dictation {
  const recognition = new RecognitionClass!();
  recognition.lang = regional(voiceLanguage());
  recognition.continuous = true;
  recognition.interimResults = true;
  let cancelled = false;
  let afterwards: (() => void) | undefined;
  recognition.onresult = ({ results }) => {
    if (!cancelled) onText(Array.from(results, (result) => result[0]?.transcript ?? "").join(""));
  };
  recognition.onerror = ({ error }) => {
    if (cancelled || error === "no-speech" || error === "aborted") return;
    showToast(error === "not-allowed" ? text().micBlocked : text().micFailed);
  };
  recognition.onend = () => (cancelled ? afterwards?.() : onEnd());
  recognition.start();
  return {
    stop: () => recognition.stop(),
    cancel: (then) => {
      cancelled = true;
      afterwards = then;
      recognition.abort();
    },
  };
}

/* Read aloud --------------------------------------------------------------- */

/** Returns false if this device has no voice for the text. */
export function speak(markdown: string, onEnd: () => void) {
  speechSynthesis.cancel();
  const plain = markdown
    .replace(/```[\s\S]*?(```|$)/g, `\n${text().codeBlock}\n`)
    .replace(/!?\[([^\]]*)\]\([^)]*\)/g, "$1")
    .replace(/[*_`#>|~]/g, "");
  const language = languageOf(plain);
  const voices = speechSynthesis.getVoices();
  const voice = voices.find((item) => item.lang.replace("_", "-") === regional(language)) ?? voices.find((item) => baseOf(item.lang.replace("_", "-")) === language);
  // An empty list means the browser hasn't loaded its voices yet, so let it try.
  if (voices.length && !voice && language === "ar") {
    showToast(text().noVoice);
    return false;
  }
  // One line at a time, because some browsers cut off long passages.
  const lines = plain.split("\n").filter((line) => /[\p{L}\p{N}]/u.test(line));
  lines.forEach((line, index) => {
    const utterance = new SpeechSynthesisUtterance(line);
    utterance.lang = voice?.lang ?? regional(language);
    if (voice) utterance.voice = voice;
    if (index === lines.length - 1) utterance.onend = onEnd;
    utterance.onerror = ({ error }) => {
      if (/unavailable/.test(error)) showToast(text().noVoice);
      onEnd();
    };
    speechSynthesis.speak(utterance);
  });
  return lines.length > 0;
}

function languageOf(words: string) {
  const arabic = words.match(/\p{Script=Arabic}/gu)?.length ?? 0;
  const latin = words.match(/\p{Script=Latin}/gu)?.length ?? 0;
  if (arabic > latin) return "ar";
  const browser = baseOf(navigator.language);
  return browser === "ar" ? "en" : browser;
}
