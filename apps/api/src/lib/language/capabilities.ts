import { BadRequestError } from "@/lib/errors/api-error";

export type RecognitionMode = "auto" | "fixed";
export type WritingStyle = "native" | "romanized";
export type SupportedLanguageCode = "en" | "ta" | "te" | "kn" | "ml" | "hi";
export type PerLanguageWritingPrefs = Record<string, WritingStyle>;

export interface LanguageCapability {
  code: SupportedLanguageCode;
  name: string;
  nativeName: string;
  romanizedLabel: string;
  overlayBadge: string;
  supportsNova3Multilingual: boolean;
  supportsNova3MultilingualHint: boolean;
  supportsNova3Monolingual: boolean;
  supportsEnglishCodeSwitching: boolean;
  supportsWritingStyle?: boolean;
  supportsRomanized: boolean;
  compatibilityNote?: string;
}

export const LANGUAGE_CAPABILITIES: Record<SupportedLanguageCode, LanguageCapability> = {
  en: {
    code: "en",
    name: "English",
    nativeName: "English",
    romanizedLabel: "English",
    overlayBadge: "EN",
    supportsNova3Multilingual: true,
    supportsNova3MultilingualHint: true,
    supportsNova3Monolingual: true,
    supportsEnglishCodeSwitching: false,
    supportsRomanized: false,
  },
  ta: {
    code: "ta",
    name: "Tamil",
    nativeName: "தமிழ்",
    romanizedLabel: "Romanized (Tanglish)",
    overlayBadge: "தமிழ்",
    supportsNova3Multilingual: true,
    supportsNova3MultilingualHint: true,
    supportsNova3Monolingual: true,
    supportsEnglishCodeSwitching: true,
    supportsRomanized: true,
  },
  te: {
    code: "te",
    name: "Telugu",
    nativeName: "తెలుగు",
    romanizedLabel: "Romanized Telugu",
    overlayBadge: "తెలుగు",
    supportsNova3Multilingual: true,
    supportsNova3MultilingualHint: true,
    supportsNova3Monolingual: true,
    supportsEnglishCodeSwitching: true,
    supportsRomanized: true,
  },
  kn: {
    code: "kn",
    name: "Kannada",
    nativeName: "ಕನ್ನಡ",
    romanizedLabel: "Romanized Kannada",
    overlayBadge: "ಕನ್ನಡ",
    supportsNova3Multilingual: true,
    supportsNova3MultilingualHint: true,
    supportsNova3Monolingual: true,
    supportsEnglishCodeSwitching: true,
    supportsRomanized: true,
  },
  ml: {
    code: "ml",
    name: "Malayalam",
    nativeName: "മലയാളം",
    romanizedLabel: "Romanized Malayalam",
    overlayBadge: "മലയാളം",
    supportsNova3Multilingual: false,
    supportsNova3MultilingualHint: false,
    supportsNova3Monolingual: true,
    supportsEnglishCodeSwitching: false,
    supportsRomanized: true,
    compatibilityNote:
      "Malayalam uses Nova-3 single-language recognition and cannot be passed as a Nova-3 multilingual hint.",
  },
  hi: {
    code: "hi",
    name: "Hindi",
    nativeName: "हिन्दी",
    romanizedLabel: "Romanized Hindi",
    overlayBadge: "हिन्दी",
    supportsNova3Multilingual: true,
    supportsNova3MultilingualHint: true,
    supportsNova3Monolingual: true,
    supportsEnglishCodeSwitching: true,
    supportsRomanized: true,
  },
};

export const INDIAN_LANGUAGE_CODES: readonly SupportedLanguageCode[] = [
  "ta",
  "te",
  "kn",
  "ml",
  "hi",
];

export const DEFAULT_PER_LANGUAGE_WRITING_PREFS: Record<string, WritingStyle> = {
  ta: "native",
  te: "native",
  kn: "native",
  ml: "native",
  hi: "native",
};

/**
 * Normalizes regional BCP-47 language codes such as `en-IN` or `ta-IN` into the
 * centralized capability registry identifier when possible.
 */
export function normalizeBaseLanguageCode(raw?: string | null): string | null {
  if (!raw) return null;
  const trimmed = raw.trim().toLowerCase();
  if (!trimmed) return null;
  if (trimmed === "multi") return "multi";
  const base = trimmed.split("-")[0];
  return base || null;
}

export function getLanguageCapability(
  raw?: string | null,
): LanguageCapability | null {
  const base = normalizeBaseLanguageCode(raw);
  if (!base || base === "multi") return null;
  return (
    LANGUAGE_CAPABILITIES[base as SupportedLanguageCode] ?? null
  );
}

export function resolveFixedLanguageOrThrow(
  raw?: string | null,
): LanguageCapability {
  const cap = getLanguageCapability(raw);
  if (!cap || !cap.supportsNova3Monolingual) {
    throw new BadRequestError(
      `Unsupported recognition language "${raw ?? ""}". Supported languages: en, ta, te, kn, ml, hi.`,
      "UNSUPPORTED_LANGUAGE",
    );
  }
  return cap;
}

export function sanitizeMultilingualHints(hints?: string[] | null): {
  validHints: SupportedLanguageCode[];
  excludedHints: string[];
} {
  if (!hints || hints.length === 0) {
    return { validHints: [], excludedHints: [] };
  }
  const validHints: SupportedLanguageCode[] = [];
  const excludedHints: string[] = [];
  const seen = new Set<string>();

  for (const rawHint of hints) {
    const cap = getLanguageCapability(rawHint);
    if (!cap) {
      excludedHints.push(rawHint);
      continue;
    }
    if (!cap.supportsNova3MultilingualHint) {
      excludedHints.push(cap.code);
      continue;
    }
    if (!seen.has(cap.code)) {
      seen.add(cap.code);
      validHints.push(cap.code);
    }
  }
  return { validHints, excludedHints };
}

export function sanitizeCustomKeyterms(terms?: string[] | null): string[] {
  if (!terms || terms.length === 0) return [];
  const cleaned: string[] = [];
  const seen = new Set<string>();

  for (const raw of terms) {
    const trimmed = raw.replace(/\s+/g, " ").trim();
    if (!trimmed || trimmed.length > 64) continue;
    const key = trimmed.toLowerCase();
    if (!seen.has(key)) {
      seen.add(key);
      cleaned.push(trimmed);
      if (cleaned.length >= 50) break;
    }
  }
  return cleaned;
}
