import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { buildDeepgramUploadConfig } from "@/lib/deepgram/service";
import { BadRequestError } from "@/lib/errors/api-error";
import {
  DEFAULT_LANGUAGE_HINTS,
  LANGUAGE_CAPABILITIES,
  REGISTRY_VERSION,
  resolveFixedLanguageOrThrow,
  sanitizeMultilingualHints,
} from "@/lib/language/capabilities";
import { formatOutputScript } from "@/lib/language/transliterate";
import { serializePreferences } from "@/lib/services/preferences.service";
import { authorizeTranscriptionSchema } from "@/lib/validation/schemas";

describe("language capability registry and Deepgram parameter builder", () => {
  it("shares a versioned registry contract with Flutter", () => {
    const contract = JSON.parse(readFileSync("../mobile/test/nova3.json", "utf8"));
    const entries = Object.values(LANGUAGE_CAPABILITIES);
    expect(REGISTRY_VERSION).toBe(contract.version);
    expect(entries.filter(c=>c.supportsNova3MultilingualHint).map(c=>c.code).sort()).toEqual(contract.hints);
    expect(entries.filter(c=>c.supportsNova3Monolingual).map(c=>c.code).sort()).toEqual(contract.fixed);
    expect(entries.filter(c=>c.supportsRomanized).map(c=>c.code).sort()).toEqual(contract.romanized);
  });

  it("uses repeated soft hints for every supported combination, including singletons", () => {
    for (const hints of [["en"], ["ta"], ["ta","en"], ["hi","en"], ["te","en"], ["kn","en"], ["ta","te","en"]]) {
      const config = buildDeepgramUploadConfig({ recognitionMode: "auto", preferredLanguageHints: hints,
        indianEnglishAccent: true, autoPunctuation: false });
      const q = new URL(config.uploadUrl).searchParams;
      expect(q.get("language")).toBe("multi");
      expect(q.getAll("language_hint")).toEqual(hints);
      expect(q.has("version")).toBe(false);
      expect(config).not.toHaveProperty("fallbackUploadUrl");
    }
  });

  it("adds tested mixed-English vocabulary after user terms for Tamil and Telugu pairs", () => {
    for (const hints of [["en", "ta"], ["te", "en"], ["hi", "en"], ["kn", "en"], ["ta", "te", "en"]]) {
      const config = buildDeepgramUploadConfig({
        recognitionMode: "auto",
        preferredLanguageHints: hints,
        autoPunctuation: true,
        customKeyterms: ["Office", "Svaram"],
      });
      const query = new URL(config.uploadUrl).searchParams;
      const terms = query.getAll("keyterm");
      expect(terms.slice(0, 2)).toEqual(["Office", "Svaram"]);
      expect(terms.filter(term => term.toLowerCase() === "office")).toHaveLength(1);
      expect(terms.includes("morning")).toBe(hints.length === 2 &&
        (hints.includes("ta") || hints.includes("te")));
      expect(query.get("redact_usage")).toBe("true");
    }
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

  it("rejects unsupported hints without silently dropping or switching models", () => {
    for (const hints of [["ta","ml","hi"], ["ur"], ["xx"], ["ta,en"]]) {
      expect(() => buildDeepgramUploadConfig({recognitionMode:"auto",
        preferredLanguageHints:hints, autoPunctuation:true})).toThrow(BadRequestError);
    }
    expect(() => resolveFixedLanguageOrThrow("xh")).toThrow(BadRequestError);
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

  it("keeps fixed recognition despite legacy English mixing, Indian English accent, keyterms, and numerals cleanly", () => {
    const bilingualTa = buildDeepgramUploadConfig({
      recognitionMode: "fixed",
      language: "ta",
      autoPunctuation: true,
      codeSwitchEnglish: true,
      indianEnglishAccent: true,
      customKeyterms: ["Svaram", "Ananya Krishnan", "Svaram"],
    });
    const taUrl = new URL(bilingualTa.uploadUrl);
    expect(taUrl.searchParams.get("language")).toBe("ta");
    expect(taUrl.searchParams.getAll("language_hint")).toEqual([]);
    expect(taUrl.searchParams.get("smart_format")).toBe("true");
    expect(taUrl.searchParams.get("numerals")).toBe("true");
    expect(taUrl.searchParams.getAll("keyterm")).toEqual(["Svaram", "Ananya Krishnan"]);
    expect(taUrl.searchParams.get("redact_usage")).toBe("true");
    expect(bilingualTa.language).toBe("ta");
    const monoTa = buildDeepgramUploadConfig({
      recognitionMode: "fixed",
      language: "ta",
      autoPunctuation: false,
      codeSwitchEnglish: false,
    });
    const monoUrl = new URL(monoTa.uploadUrl);
    expect(monoUrl.searchParams.get("language")).toBe("ta");
    expect(monoUrl.searchParams.get("smart_format")).toBe("false");
    expect(monoUrl.searchParams.get("numerals")).toBe("false");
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

  it("supports all 9 Nova-3 multilingual hints simultaneously", () => {
    const allCfg = buildDeepgramUploadConfig({
      recognitionMode: "auto",
      preferredLanguageHints: ["en", "ta", "te", "kn", "hi", "zh", "ja", "es", "de"],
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
    expect(allCfg.excludedHints).toEqual([]);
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
