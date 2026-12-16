import { describe, expect, it } from "vitest";
import { buildDeepgramUploadConfig } from "@/lib/deepgram/service";
import { BadRequestError } from "@/lib/errors/api-error";
import {
  DEFAULT_LANGUAGE_HINTS,
  LANGUAGE_CAPABILITIES,
  resolveFixedLanguageOrThrow,
  sanitizeMultilingualHints,
} from "@/lib/language/capabilities";
import { formatOutputScript } from "@/lib/language/transliterate";
import { serializePreferences } from "@/lib/services/preferences.service";
import { authorizeTranscriptionSchema } from "@/lib/validation/schemas";

describe("language capability registry and Deepgram parameter builder", () => {
  it("constrains auto recognition and keeps bilingual retry settings", () => {
    const config = (preferredLanguageHints: string[]) => buildDeepgramUploadConfig({
      recognitionMode: "auto", preferredLanguageHints, autoPunctuation: false,
      indianEnglishAccent: true, customKeyterms: ["Swaram"],
    });
    expect(config(["ta"]).deepgramLanguage).toBe("ta");
    expect(config(["en"]).deepgramLanguage).toBe("en-IN");
    for (const code of ["te", "kn"]) {
      expect(config([code]).deepgramLanguage).toBe("multi");
      expect(config([code]).allowedLanguages).toEqual([code]);
    }
    const pair = config(["en", "hi"]);
    expect(pair.allowedLanguages).toEqual(["en", "hi"]);
    const strict = new URL(pair.fallbackUploadUrl!).searchParams;
    expect(strict.get("language")).toBe("hi");
    expect(strict.get("keyterm")).toBe("Swaram");
    expect(strict.has("language_hint")).toBe(false);
    expect(strict.get("punctuate")).toBe("false");
    expect(config(["ta", "hi", "en"]).fallbackUploadUrl).toBeNull();
    expect(() => config(["ml", "ur"])).toThrow(BadRequestError);
  });

  it("builds unrestricted Nova-3 auto config without language_hint", () => {
    const cfg = buildDeepgramUploadConfig({
      recognitionMode: "auto",
      language: null,
      preferredLanguageHints: [],
      autoPunctuation: true,
    });

    const url = new URL(cfg.uploadUrl);
    expect(url.searchParams.get("model")).toBe("nova-3");
    expect(url.searchParams.get("language")).toBe("multi");
    expect(url.searchParams.getAll("language_hint")).toEqual([]);
    expect(cfg.excludedHints).toEqual([]);
  });

  it("includes supported multilingual hints and excludes Malayalam from multi hints", () => {
    const cfg = buildDeepgramUploadConfig({
      recognitionMode: "auto",
      preferredLanguageHints: ["ta", "ml", "hi"],
      autoPunctuation: true,
    });

    const url = new URL(cfg.uploadUrl);
    expect(url.searchParams.get("language")).toBe("multi");
    expect(url.searchParams.getAll("language_hint")).toEqual(["ta", "hi"]);
    expect(cfg.excludedHints).toEqual(["ml"]);
  });

  it("uses dedicated Nova-3 monolingual configuration for Malayalam and fixed languages", () => {
    const mlCfg = buildDeepgramUploadConfig({
      recognitionMode: "fixed",
      language: "ml",
      autoPunctuation: true,
    });
    const url = new URL(mlCfg.uploadUrl);
    expect(url.searchParams.get("model")).toBe("nova-3");
    expect(url.searchParams.get("language")).toBe("ml");
    expect(url.searchParams.getAll("language_hint")).toEqual([]);

    expect(resolveFixedLanguageOrThrow("ta-IN").code).toBe("ta");
    expect(sanitizeMultilingualHints(["kn", "te", "ml"]).validHints).toEqual([
      "kn",
      "te",
    ]);
  });

  it("rejects unsupported fixed languages cleanly without falling back to English", () => {
    expect(() =>
      buildDeepgramUploadConfig({
        recognitionMode: "fixed",
        language: "xx-invalid",
        autoPunctuation: true,
      }),
    ).toThrow(BadRequestError);

    expect(() =>
      authorizeTranscriptionSchema.parse({ language: "invalid code!!" }),
    ).toThrow();
  });

  it("enables bilingual code-switching, Indian English accent, keyterms, and numerals cleanly", () => {
    const bilingualTa = buildDeepgramUploadConfig({
      recognitionMode: "fixed",
      language: "ta",
      autoPunctuation: true,
      codeSwitchEnglish: true,
      indianEnglishAccent: true,
      customKeyterms: ["Svaram", "Ananya Krishnan", "Svaram"],
    });
    const taUrl = new URL(bilingualTa.uploadUrl);
    expect(taUrl.searchParams.get("language")).toBe("multi");
    expect(taUrl.searchParams.getAll("language_hint")).toEqual(["ta", "en-IN"]);
    expect(taUrl.searchParams.get("smart_format")).toBe("true");
    expect(taUrl.searchParams.get("numerals")).toBe("true");
    expect(taUrl.searchParams.getAll("keyterm")).toEqual(["Svaram", "Ananya Krishnan"]);
    expect(taUrl.searchParams.get("redact_usage")).toBe("true");
    expect(bilingualTa.language).toBe("ta");
    expect(bilingualTa.allowedLanguages).toEqual(["ta", "en"]);
    const strictTaUrl = new URL(bilingualTa.fallbackUploadUrl!);
    expect(strictTaUrl.searchParams.get("language")).toBe("ta");
    expect(strictTaUrl.searchParams.getAll("language_hint")).toEqual([]);

    const monoTa = buildDeepgramUploadConfig({
      recognitionMode: "fixed",
      language: "ta",
      autoPunctuation: false,
      codeSwitchEnglish: false,
    });
    const monoUrl = new URL(monoTa.uploadUrl);
    expect(monoUrl.searchParams.get("language")).toBe("ta");
    expect(monoTa.fallbackUploadUrl).toBeNull();
    expect(monoTa.allowedLanguages).toEqual(["ta"]);
    expect(monoUrl.searchParams.get("smart_format")).toBeNull();
    expect(monoUrl.searchParams.get("punctuate")).toBe("false");

    const enIn = buildDeepgramUploadConfig({
      recognitionMode: "fixed",
      language: "en",
      autoPunctuation: true,
      indianEnglishAccent: true,
    });
    expect(new URL(enIn.uploadUrl).searchParams.get("language")).toBe("en-IN");
  });
});

describe("deterministic Indic native and romanized transliteration", () => {
  it("preserves native script when writingStyle is native", () => {
    const text = "நாளைக்கு meeting இருக்கு.";
    expect(
      formatOutputScript({
        text,
        recognitionMode: "fixed",
        targetLanguage: "ta",
        writingStyle: "native",
      }),
    ).toBe("நாளைக்கு meeting இருக்கு.");
  });

  it("transliterates mixed Tamil + English without altering English words or numbers", () => {
    const formatted = formatOutputScript({
      text: "நாளைக்கு 3 PM meeting இருக்கு.",
      recognitionMode: "fixed",
      targetLanguage: "ta",
      writingStyle: "romanized",
    });

    expect(formatted).toContain("3 PM meeting");
    expect(formatted).not.toMatch(/[\u0B80-\u0BFF]/);
    expect(formatted.endsWith(".")).toBe(true);
  });

  it("transliterates Hindi, Telugu, Kannada, and Malayalam without translating English words", () => {
    const samples = [
      { code: "hi", text: "आज project review है।" },
      { code: "te", text: "నేను office కి వెళ్తున్నాను." },
      { code: "kn", text: "ನಾನು team call ನಲ್ಲಿ ಇದ್ದೇನೆ." },
      { code: "ml", text: "ഞാൻ office ലേക്ക് പോകുകയാണ്." },
    ];

    for (const sample of samples) {
      const result = formatOutputScript({
        text: sample.text,
        recognitionMode: "fixed",
        targetLanguage: sample.code,
        writingStyle: "romanized",
      });
      expect(result.length).toBeGreaterThan(5);
      // Preserves embedded English keywords
      expect(
        result.includes("project") ||
          result.includes("office") ||
          result.includes("team"),
      ).toBe(true);
      // Removes all non-ASCII Indic glyphs
      expect(result).not.toMatch(/[\u0900-\u0D7F]/);
    }
  });

  it("applies accurate Hindi anusvara and Tamil post-nasal/cluster voicing rules", () => {
    const hiOut = formatOutputScript({
      text: "मैं घर में हूँ और यह संभव है",
      recognitionMode: "fixed",
      targetLanguage: "hi",
      writingStyle: "romanized",
    });
    expect(hiOut.toLowerCase()).toContain("main");
    expect(hiOut.toLowerCase()).toContain("men");
    expect(hiOut.toLowerCase()).toContain("sambhav");

    const taOut = formatOutputScript({
      text: "இந்த பச்சை தங்கம் ரொம்ப நன்றி",
      recognitionMode: "fixed",
      targetLanguage: "ta",
      writingStyle: "romanized",
    });
    expect(taOut.toLowerCase()).toContain("indha");
    expect(taOut.toLowerCase()).toContain("pachchai");
    expect(taOut.toLowerCase()).toContain("thangam");
    expect(taOut.toLowerCase()).toContain("romba");
    expect(taOut.toLowerCase()).toContain("nandri");
  });

  it("formats mixed-language multilingual transcripts according to each language's selected style", () => {
    const mixed = formatOutputScript({
      text: "நாளைக்கு meeting இருக்கு और मैं office से आ रहा हूँ तथा తెలుగులో మాట్లాడుతున్నాను.",
      recognitionMode: "auto",
      writingStyle: "native",
      perLanguageWritingPreferences: {
        ta: "romanized",
        te: "native",
        kn: "native",
        ml: "native",
        hi: "romanized",
      },
    });
    // Tamil -> Tanglish (no Tamil chars)
    expect(mixed).not.toMatch(/[\u0B80-\u0BFF]/);
    // Hindi -> Hinglish (no Devanagari chars)
    expect(mixed).not.toMatch(/[\u0900-\u097F]/);
    // Telugu -> Native script preserved!
    expect(mixed).toMatch(/[\u0C00-\u0C7F]/);
    expect(mixed).toContain("meeting");
    expect(mixed).toContain("office");
  });

  it("routes single-selected Malayalam in multilingual mode safely to monolingual Nova-3", () => {
    const mlAuto = buildDeepgramUploadConfig({
      recognitionMode: "auto",
      preferredLanguageHints: ["ml"],
      autoPunctuation: true,
    });
    expect(new URL(mlAuto.uploadUrl).searchParams.get("language")).toBe("ml");
    expect(new URL(mlAuto.uploadUrl).searchParams.getAll("language_hint")).toEqual([]);
  });

  it("supports all 9 Nova-3 multilingual hints simultaneously", () => {
    const allCfg = buildDeepgramUploadConfig({
      recognitionMode: "auto",
      preferredLanguageHints: ["en", "ta", "te", "kn", "ml", "hi", "zh", "ja", "es", "de"],
      autoPunctuation: true,
    });
    const url = new URL(allCfg.uploadUrl);
    expect(url.searchParams.get("language")).toBe("multi");
    expect(url.searchParams.getAll("language_hint")).toEqual([
      "en",
      "ta",
      "te",
      "kn",
      "hi",
      "zh",
      "ja",
      "es",
      "de",
    ]);
    expect(allCfg.excludedHints).toEqual(["ml"]);
  });

  it("includes all 103 Deepgram Nova-3 languages with English default and preserves regional variants", () => {
    const entries = Object.values(LANGUAGE_CAPABILITIES);
    expect(entries).toHaveLength(103);
    expect(entries.filter((c) => c.supportsNova3MultilingualHint)).toHaveLength(55);
    expect(entries.filter((c) => !c.supportsNova3MultilingualHint)).toHaveLength(48);
    expect(DEFAULT_LANGUAGE_HINTS).toEqual(["en"]);

    expect(resolveFixedLanguageOrThrow("zh-HK").code).toBe("zh-HK");
    expect(resolveFixedLanguageOrThrow("zh-TW").code).toBe("zh-TW");
    expect(resolveFixedLanguageOrThrow("nl-BE").code).toBe("nl-BE");
    expect(resolveFixedLanguageOrThrow("zh-CN").code).toBe("zh");
    expect(resolveFixedLanguageOrThrow("zh-Hant").code).toBe("zh-TW");

    const urAuto = buildDeepgramUploadConfig({
      recognitionMode: "auto",
      preferredLanguageHints: ["ur"],
      autoPunctuation: true,
    });
    expect(new URL(urAuto.uploadUrl).searchParams.get("language")).toBe("ur");
    expect(new URL(urAuto.uploadUrl).searchParams.getAll("language_hint")).toEqual([]);
  });

  it("serializes default preferences with multilingual disabled and English selected", () => {
    const now = new Date("2026-12-16T00:00:00Z");
    const serialized = serializePreferences({
      id: "pref-1",
      userId: "user-1",
      recognitionMode: "fixed",
      preferredLanguage: "en",
      writingStyle: "native",
      perLanguageWritingPreferences: {
        ta: "native",
        te: "native",
        kn: "native",
        ml: "native",
        hi: "native",
      },
      preferredLanguageHints: ["en"],
      settingsUpdatedAt: now,
      transcriptionLanguageMode: "specific",
      autoPunctuation: true,
      autoCapitalization: true,
      historyEnabled: true,
      hapticFeedback: true,
      floatingEnabled: true,
      createdAt: now,
      updatedAt: now,
    });

    expect(serialized.recognitionMode).toBe("fixed");
    expect(serialized.preferredLanguage).toBe("en");
    expect(serialized.transcriptionLanguageMode).toBe("specific");
    expect(serialized.preferredLanguageHints).toEqual(["en"]);
  });
});
