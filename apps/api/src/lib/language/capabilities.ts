import { BadRequestError } from "@/lib/errors/api-error";

// Deepgram hosted Nova-3, https://developers.deepgram.com/docs/nova-3-language-prompting
export const REGISTRY_VERSION = "nova-3/2026-10-23";
export type RecognitionMode = "auto" | "fixed";
export type WritingStyle = "native" | "romanized";

/**
 * All 103 official Deepgram Nova-3 language identifiers (55 multilingual + 48
 * monolingual-only), verified against Deepgram's Models & Languages docs and
 * Nova-3 Language Prompting docs.
 */
export type SupportedLanguageCode =
  | "af"
  | "ar"
  | "be"
  | "bn"
  | "bs"
  | "bg"
  | "ca"
  | "zh-HK"
  | "zh"
  | "hr"
  | "cs"
  | "da"
  | "nl"
  | "en"
  | "et"
  | "fi"
  | "nl-BE"
  | "fr"
  | "gl"
  | "de"
  | "el"
  | "gu"
  | "he"
  | "hi"
  | "hu"
  | "id"
  | "it"
  | "ja"
  | "kn"
  | "ko"
  | "lv"
  | "lt"
  | "mk"
  | "ms"
  | "mr"
  | "no"
  | "fa"
  | "pl"
  | "pt"
  | "ro"
  | "ru"
  | "sr"
  | "sk"
  | "sl"
  | "es"
  | "sv"
  | "tl"
  | "ta"
  | "te"
  | "th"
  | "tr"
  | "uk"
  | "vi"
  | "xh"
  | "zu"
  | "ab"
  | "ady"
  | "ak"
  | "sq"
  | "am"
  | "hy"
  | "as"
  | "az"
  | "eu"
  | "brx"
  | "ckb"
  | "zh-TW"
  | "dv"
  | "mhr"
  | "ka"
  | "ha"
  | "is"
  | "kbd"
  | "kab"
  | "kln"
  | "ks"
  | "kk"
  | "rw"
  | "kok"
  | "ky"
  | "lg"
  | "luo"
  | "ml"
  | "mn"
  | "ne"
  | "kmr"
  | "or"
  | "ps"
  | "pa"
  | "sat"
  | "sd"
  | "si"
  | "nr"
  | "sw"
  | "dav"
  | "tn"
  | "ur"
  | "ug"
  | "uz"
  | "ve"
  | "cy"
  | "fy"
  | "yo";

export type PerLanguageWritingPrefs = Record<string, WritingStyle>;

export interface LanguageCapability {
  code: SupportedLanguageCode;
  name: string;
  nativeName: string;
  romanizedLabel: string;
  romanizedShortName?: string;
  overlayBadge: string;
  supportsNova3Multilingual: boolean;
  supportsNova3MultilingualHint: boolean;
  supportsNova3Monolingual: boolean;
  supportsEnglishCodeSwitching: boolean;
  supportsWritingStyle?: boolean;
  supportsRomanized: boolean;
  compatibilityNote?: string;
}

type BaseLangSeed = readonly [
  code: SupportedLanguageCode,
  name: string,
  nativeName: string,
  overlayBadge?: string,
];

function makeMultilingualEntry([
  code,
  name,
  nativeName,
  overlayBadge,
]: BaseLangSeed): LanguageCapability {
  return {
    code,
    name,
    nativeName,
    romanizedLabel: name,
    overlayBadge: overlayBadge ?? code.toUpperCase(),
    supportsNova3Multilingual: true,
    supportsNova3MultilingualHint: true,
    supportsNova3Monolingual: code !== "xh",
    supportsEnglishCodeSwitching: code !== "en",
    supportsRomanized: false,
  };
}

function makeMonolingualEntry([
  code,
  name,
  nativeName,
  overlayBadge,
]: BaseLangSeed): LanguageCapability {
  return {
    code,
    name,
    nativeName,
    romanizedLabel: name,
    overlayBadge: overlayBadge ?? code.toUpperCase(),
    supportsNova3Multilingual: false,
    supportsNova3MultilingualHint: false,
    supportsNova3Monolingual: true,
    supportsEnglishCodeSwitching: false,
    supportsRomanized: false,
    compatibilityNote: `${name} uses Nova-3 single-language recognition and runs standalone when selected.`,
  };
}

const MULTILINGUAL_SEEDS: readonly BaseLangSeed[] = [
  ["en", "English", "English", "EN"],
  ["af", "Afrikaans", "Afrikaans"],
  ["ar", "Arabic", "العربية"],
  ["be", "Belarusian", "Беларуская"],
  ["bn", "Bengali", "বাংলা"],
  ["bs", "Bosnian", "Bosanski"],
  ["bg", "Bulgarian", "Български"],
  ["ca", "Catalan", "Català"],
  ["zh-HK", "Chinese (Cantonese, Traditional)", "廣東話", "HK"],
  ["zh", "Chinese (Mandarin, Simplified)", "中文", "中文"],
  ["hr", "Croatian", "Hrvatski"],
  ["cs", "Czech", "Čeština"],
  ["da", "Danish", "Dansk"],
  ["nl", "Dutch", "Nederlands"],
  ["et", "Estonian", "Eesti"],
  ["fi", "Finnish", "Suomi"],
  ["nl-BE", "Flemish", "Vlaams", "BE"],
  ["fr", "French", "Français"],
  ["gl", "Galician", "Galego"],
  ["de", "German", "Deutsch"],
  ["el", "Greek", "Ελληνικά"],
  ["gu", "Gujarati", "ગુજરાતી"],
  ["he", "Hebrew", "עברית"],
  ["hu", "Hungarian", "Magyar"],
  ["id", "Indonesian", "Bahasa Indonesia"],
  ["it", "Italian", "Italiano"],
  ["ja", "Japanese", "日本語", "日本語"],
  ["ko", "Korean", "한국어", "한국어"],
  ["lv", "Latvian", "Latviešu"],
  ["lt", "Lithuanian", "Lietuvių"],
  ["mk", "Macedonian", "Македонски"],
  ["ms", "Malay", "Bahasa Melayu"],
  ["mr", "Marathi", "मराठी"],
  ["no", "Norwegian", "Norsk"],
  ["fa", "Persian", "فارسی"],
  ["pl", "Polish", "Polski"],
  ["pt", "Portuguese", "Português"],
  ["ro", "Romanian", "Română"],
  ["ru", "Russian", "Русский"],
  ["sr", "Serbian", "Српски"],
  ["sk", "Slovak", "Slovenčina"],
  ["sl", "Slovenian", "Slovenščina"],
  ["es", "Spanish", "Español"],
  ["sv", "Swedish", "Svenska"],
  ["tl", "Tagalog", "Tagalog"],
  ["th", "Thai", "ไทย"],
  ["tr", "Turkish", "Türkçe"],
  ["uk", "Ukrainian", "Українська"],
  ["vi", "Vietnamese", "Tiếng Việt"],
  ["xh", "Xhosa", "isiXhosa"],
  ["zu", "Zulu", "isiZulu"],
];

const MONOLINGUAL_SEEDS: readonly BaseLangSeed[] = [
  ["ab", "Abkhazian", "Аԥсуа бызшәа"],
  ["ady", "Adyghe", "Адыгабзэ"],
  ["ak", "Akan", "Akan"],
  ["sq", "Albanian", "Shqip"],
  ["am", "Amharic", "አማርኛ"],
  ["hy", "Armenian", "Հայերեն"],
  ["as", "Assamese", "অসমীয়া"],
  ["az", "Azerbaijani", "Azərbaycan dili"],
  ["eu", "Basque (Euskera)", "Euskara"],
  ["brx", "Bodo", "बड़ो"],
  ["ckb", "Central Kurdish", "کوردیی ناوەندی"],
  ["zh-TW", "Chinese (Mandarin, Traditional)", "繁體中文", "TW"],
  ["dv", "Divehi", "ދިވެހި"],
  ["mhr", "Eastern Mari", "Олык марий"],
  ["ka", "Georgian", "ქართული"],
  ["ha", "Hausa", "Hausa"],
  ["is", "Icelandic", "Íslenska"],
  ["kbd", "Kabardian", "Къэбэрдейбзэ"],
  ["kab", "Kabyle", "Taqbaylit"],
  ["kln", "Kalenjin", "Kalenjin"],
  ["ks", "Kashmiri", "कॉशुर"],
  ["kk", "Kazakh", "Қазақ тілі"],
  ["rw", "Kinyarwanda", "Ikinyarwanda"],
  ["kok", "Konkani", "कोंकणी"],
  ["ky", "Kyrgyz", "Кыргызча"],
  ["lg", "Luganda", "Oluganda"],
  ["luo", "Luo", "Dholuo"],
  ["mn", "Mongolian", "Монгол хэл"],
  ["ne", "Nepali", "नेपाली"],
  ["kmr", "Northern Kurdish", "Kurmancî"],
  ["or", "Odia", "ଓଡ଼ିଆ"],
  ["ps", "Pashto", "پښتو"],
  ["pa", "Punjabi", "ਪੰਜਾਬੀ"],
  ["sat", "Santali", "ᱥᱟᱱᱛᱟᱲᱤ"],
  ["sd", "Sindhi", "سنڌي"],
  ["si", "Sinhala", "සිංහල"],
  ["nr", "Southern Ndebele", "isiNdebele"],
  ["sw", "Swahili", "Kiswahili"],
  ["dav", "Taita", "Kitaita"],
  ["tn", "Tswana", "Setswana"],
  ["ur", "Urdu", "اردو"],
  ["ug", "Uyghur", "ئۇيغۇرچە"],
  ["uz", "Uzbek", "Oʻzbekcha"],
  ["ve", "Venda", "Tshivenḓa"],
  ["cy", "Welsh", "Cymraeg"],
  ["fy", "Western Frisian", "Frysk"],
  ["yo", "Yoruba", "Yorùbá"],
];

const ROMANIZED_LANGUAGES: Record<
  "ta" | "te" | "kn" | "ml" | "hi",
  LanguageCapability
> = {
  ta: {
    code: "ta",
    name: "Tamil",
    nativeName: "தமிழ்",
    romanizedLabel: "Romanized (Tanglish)",
    romanizedShortName: "Tanglish",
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
    romanizedShortName: "Tenglish",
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
    romanizedShortName: "Kanglish",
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
    romanizedShortName: "Manglish",
    overlayBadge: "മലയാളം",
    supportsNova3Multilingual: false,
    supportsNova3MultilingualHint: false,
    supportsNova3Monolingual: true,
    supportsEnglishCodeSwitching: false,
    supportsRomanized: true,
    compatibilityNote:
      "Malayalam uses Nova-3 single-language recognition and runs standalone when selected.",
  },
  hi: {
    code: "hi",
    name: "Hindi",
    nativeName: "हिन्दी",
    romanizedLabel: "Romanized Hindi",
    romanizedShortName: "Hinglish",
    overlayBadge: "हिन्दी",
    supportsNova3Multilingual: true,
    supportsNova3MultilingualHint: true,
    supportsNova3Monolingual: true,
    supportsEnglishCodeSwitching: true,
    supportsRomanized: true,
  },
};

const builtEntries: Record<string, LanguageCapability> = {
  ...ROMANIZED_LANGUAGES,
};
for (const seed of MULTILINGUAL_SEEDS) {
  builtEntries[seed[0]] = makeMultilingualEntry(seed);
}
for (const seed of MONOLINGUAL_SEEDS) {
  builtEntries[seed[0]] = makeMonolingualEntry(seed);
}

export const LANGUAGE_CAPABILITIES = builtEntries as Record<
  SupportedLanguageCode,
  LanguageCapability
>;

export const DEFAULT_LANGUAGE_HINTS: readonly SupportedLanguageCode[] = ["en"];
export const DEFAULT_FIXED_LANGUAGE: SupportedLanguageCode = "en";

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

const CANONICAL_CODE_LOOKUP: ReadonlyMap<string, SupportedLanguageCode> = new Map(
  (Object.keys(LANGUAGE_CAPABILITIES) as SupportedLanguageCode[]).map((code) => [
    code.toLowerCase(),
    code,
  ]),
);

const CODE_ALIASES: Readonly<Record<string, SupportedLanguageCode>> = {
  "zh-cn": "zh",
  "zh-hans": "zh",
  "zh-hant": "zh-TW",
};

/**
 * Normalizes regional BCP-47 language codes such as `en-IN`, `zh-hk`, or `nl-be`
 * into the centralized canonical Deepgram Nova-3 capability identifier.
 */
export function normalizeBaseLanguageCode(raw?: string | null): string | null {
  if (!raw) return null;
  const trimmed = raw.trim().toLowerCase();
  if (!trimmed) return null;
  if (trimmed === "multi") return "multi";

  if (!/^[a-z]{2,3}(-[a-z]{2,4})?$/.test(trimmed)) return null;
  const alias = CODE_ALIASES[trimmed];
  if (alias) return alias;

  const exact = CANONICAL_CODE_LOOKUP.get(trimmed);
  if (exact) return exact;

  const base = trimmed.split("-")[0];
  if (!base) return null;
  return CANONICAL_CODE_LOOKUP.get(base) ?? base;
}

export function getLanguageCapability(
  raw?: string | null,
): LanguageCapability | null {
  const canonical = normalizeBaseLanguageCode(raw);
  if (!canonical || canonical === "multi") return null;
  return (
    LANGUAGE_CAPABILITIES[canonical as SupportedLanguageCode] ?? null
  );
}

export function resolveFixedLanguageOrThrow(
  raw?: string | null,
): LanguageCapability {
  const cap = getLanguageCapability(raw);
  if (!cap || !cap.supportsNova3Monolingual) {
    throw new BadRequestError(
      `Unsupported recognition language "${raw ?? ""}". Supported Deepgram Nova-3 languages: ${Object.keys(LANGUAGE_CAPABILITIES).length} codes.`,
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
      if (!excludedHints.includes(cap.code)) {
        excludedHints.push(cap.code);
      }
      continue;
    }
    if (!seen.has(cap.code)) {
      seen.add(cap.code);
      validHints.push(cap.code);
    }
  }
  return { validHints, excludedHints };
}

export function sanitizeSelectedLanguages(
  codes?: string[] | null,
): SupportedLanguageCode[] {
  if (!codes || codes.length === 0) return [];
  const valid: SupportedLanguageCode[] = [];
  const seen = new Set<string>();
  for (const raw of codes) {
    const cap = getLanguageCapability(raw);
    if (!cap || seen.has(cap.code)) continue;
    seen.add(cap.code);
    valid.push(cap.code);
    if (valid.length >= 105) break;
  }
  return valid;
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

// Sole resolver for native and Flutter authorizations. Script never enters ASR.
export function resolveRecognition(mode: RecognitionMode, primary: string | null,
  selected: string[] = [], indianEnglish = false) {
  if (mode === "fixed") {
    const language = resolveFixedLanguageOrThrow(primary).code;
    return { language, deepgramLanguage: language === "en" && indianEnglish ? "en-IN" : language,
      languageHints: [] as SupportedLanguageCode[] };
  }
  const { validHints, excludedHints } = sanitizeMultilingualHints(selected);
  if (mode !== "auto" || excludedHints.length) {
    throw new BadRequestError("This selection cannot be used with multilingual recognition. Use a supported hint or turn off multilingual mode.", "UNSUPPORTED_LANGUAGE");
  }
  return { language: "multi", deepgramLanguage: "multi", languageHints: validHints };
}
