import { describe, expect, it } from "vitest";
import { buildDeepgramUploadConfig } from "@/lib/deepgram/service";
import { BadRequestError } from "@/lib/errors/api-error";
import {
  resolveFixedLanguageOrThrow,
  sanitizeMultilingualHints,
} from "@/lib/language/capabilities";
import { formatOutputScript } from "@/lib/language/transliterate";
import { authorizeTranscriptionSchema } from "@/lib/validation/schemas";

describe("language capability registry and Deepgram parameter builder", () => {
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
});
