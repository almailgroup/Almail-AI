/** Voice typing and read aloud, both from the browser. */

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

/** Reports the whole transcript each time it changes. Returns a function that stops it. */
export function dictate(onText: (text: string) => void, onEnd: (error?: string) => void) {
  const recognition = new RecognitionClass!();
  recognition.lang = navigator.language;
  recognition.continuous = true;
  recognition.interimResults = true;
  let error: string | undefined;
  recognition.onresult = ({ results }) =>
    onText(Array.from(results, (result) => result[0]?.transcript ?? "").join(""));
  recognition.onerror = (event) => {
    if (event.error === "not-allowed") error = "Allow microphone access to use voice typing.";
    else if (event.error !== "no-speech" && event.error !== "aborted") error = "Voice typing stopped working. Try again.";
  };
  recognition.onend = () => onEnd(error);
  recognition.start();
  return () => recognition.stop();
}

export function speak(markdown: string, onEnd: () => void) {
  speechSynthesis.cancel();
  const plain = markdown
    .replace(/```[\s\S]*?(```|$)/g, " Code block. ")
    .replace(/!?\[([^\]]*)\]\([^)]*\)/g, "$1")
    .replace(/[*_`#>|~]/g, "");
  const utterance = new SpeechSynthesisUtterance(plain);
  utterance.onend = onEnd;
  utterance.onerror = onEnd;
  speechSynthesis.speak(utterance);
}
