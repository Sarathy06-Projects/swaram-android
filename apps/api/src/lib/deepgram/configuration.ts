import { resolveRecognition, sanitizeCustomKeyterms, type RecognitionMode } from "@/lib/language/capabilities";
const DEEPGRAM_LISTEN_URL = "https://api.deepgram.com/v1/listen";

// Paired comparisons recovered embedded English in Tamil and Telugu clips.
// Keep the default scoped to those pairs. Kannada lost regional words in
// the same comparison, so it uses only the user's vocabulary.
const MIXED_ENGLISH_KEYTERMS = [
  "morning", "meeting", "office", "project", "update", "tomorrow",
  "download", "file", "email", "share", "report", "team", "lunch",
  "client", "message", "schedule", "please", "check", "video",
  "recording", "time", "phone",
];
export interface DeepgramPrerecordedConfig {
  uploadUrl: string;
  model: string;
  recognitionMode: RecognitionMode;
  language: string;
  deepgramLanguage: string;
  languageHints: string[];
  excludedHints: string[];
  codeSwitchActive: boolean;
  keyterms: string[];
  smartFormat: boolean;
  numerals: boolean;
  punctuate: boolean;
}

export function buildDeepgramUploadConfig(options: {
  recognitionMode?: RecognitionMode;
  language?: string | null;
  preferredLanguageHints?: string[] | null;
  autoPunctuation: boolean;
  codeSwitchEnglish?: boolean;
  indianEnglishAccent?: boolean;
  customKeyterms?: string[] | null;
}): DeepgramPrerecordedConfig {
  const rawLang = options.language?.trim() || null;
  const inferredMode: RecognitionMode =
    options.recognitionMode ??
    (!rawLang || rawLang === "multi" ? "auto" : "fixed");

  const recognition = resolveRecognition(inferredMode, rawLang,
    options.preferredLanguageHints ?? [], options.indianEnglishAccent);
  const hints = recognition.languageHints;
  const useMixedVocabulary = hints.length === 2 && hints.includes("en") &&
    (hints.includes("ta") || hints.includes("te"));
  const keyterms = sanitizeCustomKeyterms([
    ...(options.customKeyterms ?? []),
    ...(useMixedVocabulary ? MIXED_ENGLISH_KEYTERMS : []),
  ]);
  // Set every formatting option explicitly so provider defaults cannot
  // silently change the text contract when punctuation is disabled.
  const params = new URLSearchParams({
    model: "nova-3",
    smart_format: String(options.autoPunctuation),
    punctuate: String(options.autoPunctuation),
    numerals: String(options.autoPunctuation),
  });
  for (const term of keyterms) params.append("keyterm", term);
  if (keyterms.length) params.set("redact_usage", "true");

  params.set("language", recognition.deepgramLanguage);
  for (const code of recognition.languageHints) params.append("language_hint", code);
  return {
    ...recognition,
    uploadUrl: `${DEEPGRAM_LISTEN_URL}?${params}`,
    model: "nova-3",
    recognitionMode: inferredMode,
    excludedHints: [],
    codeSwitchActive: inferredMode === "auto",
    keyterms,
    smartFormat: options.autoPunctuation,
    numerals: options.autoPunctuation,
    punctuate: options.autoPunctuation,
  };
}

