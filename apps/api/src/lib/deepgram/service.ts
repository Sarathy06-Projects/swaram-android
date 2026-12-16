import "server-only";
import { BadRequestError, UpstreamError } from "@/lib/errors/api-error";
import {
  getLanguageCapability,
  resolveFixedLanguageOrThrow,
  sanitizeCustomKeyterms,
  sanitizeMultilingualHints,
  type RecognitionMode,
} from "@/lib/language/capabilities";
import { getOptionalEnv, requireEnv } from "@/lib/utils/env";

const DEEPGRAM_AUTH_GRANT_URL = "https://api.deepgram.com/v1/auth/grant";
const DEEPGRAM_LISTEN_URL = "https://api.deepgram.com/v1/listen";
const REQUEST_TIMEOUT_MS = 8000;
const GRANT_TTL_SECONDS = 30;

// Only the two fixed Deepgram operations below receive the permanent key.
function deepgramRequest(url: string, init: RequestInit) {
  const apiKey = requireEnv("DEEPGRAM_API_KEY");
  return fetch(url, {
    ...init,
    headers: { Authorization: `Token ${apiKey}`, "Content-Type": "application/json" },
    redirect: "error",
    cache: "no-store",
    signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
  });
}

export interface DeepgramGrantResult {
  accessToken: string;
  expiresIn: number;
}

export interface DeepgramPrerecordedConfig {
  uploadUrl: string;
  fallbackUploadUrl?: string | null;
  allowedLanguages: string[];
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

/**
 * Generates a short-lived Deepgram JWT using POST /v1/auth/grant.
 * The returned Bearer token carries usage::write scope for /v1/listen
 * and cannot access Deepgram project or key management endpoints.
 */
export async function grantDeepgramTemporaryToken(): Promise<DeepgramGrantResult> {
  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const response = await deepgramRequest(DEEPGRAM_AUTH_GRANT_URL, {
        method: "POST",
        body: JSON.stringify({ ttl_seconds: GRANT_TTL_SECONDS }),
      });

      if (!response.ok) {
        if (response.status >= 500 && attempt === 0) {
          continue;
        }
        throw new UpstreamError(
          `Deepgram token grant failed with status ${response.status}`,
          "DEEPGRAM_AUTH_FAILED",
        );
      }

      const data = (await response.json()) as {
        access_token?: string;
        expires_in?: number;
      };

      if (
        typeof data?.access_token !== "string" ||
        !/^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/.test(data.access_token) ||
        data.access_token === requireEnv("DEEPGRAM_API_KEY") ||
        typeof data.expires_in !== "number" ||
        !Number.isInteger(data.expires_in) ||
        data.expires_in <= 0 || data.expires_in > GRANT_TTL_SECONDS
      ) {
        throw new UpstreamError(
          "Deepgram token grant returned an invalid payload",
          "DEEPGRAM_INVALID_RESPONSE",
        );
      }

      return {
        accessToken: data.access_token,
        expiresIn: data.expires_in,
      };
    } catch (error) {
      if (error instanceof UpstreamError) {
        throw error;
      }
    }
  }

  throw new UpstreamError(
    "Unable to reach Deepgram auth service",
    "DEEPGRAM_UNAVAILABLE",
  );
}

function buildBaseListenParams(
  autoPunctuation: boolean,
  keyterms: string[],
): URLSearchParams {
  const params = new URLSearchParams({
    model: "nova-3",
  });
  if (autoPunctuation) {
    params.set("smart_format", "true");
    params.set("numerals", "true");
  } else {
    params.set("punctuate", "false");
  }
  for (const term of keyterms) {
    params.append("keyterm", term);
  }
  if (keyterms.length > 0) {
    params.set("redact_usage", "true");
  }
  return params;
}

/**
 * Builds the verified Nova-3 prerecorded upload URL using the centralized capability
 * registry:
 * - Automatic mode: `model=nova-3&language=multi`, appending repeated `language_hint`
 *   only when explicitly configured and supported in Nova-3 multilingual.
 * - Fixed-language mode: bilingual `language + English` when enabled, with a strict
 *   monolingual `fallbackUploadUrl` and `allowedLanguages` so accidental drift into
 *   other languages (e.g. Tamil misclassified as Telugu) is rejected and retried strictly.
 */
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

  const keyterms = sanitizeCustomKeyterms(options.customKeyterms);
  const params = buildBaseListenParams(options.autoPunctuation, keyterms);

  if (inferredMode === "auto") {
    const { validHints, excludedHints } = sanitizeMultilingualHints(
      options.preferredLanguageHints,
    );
    // A single selection is a language constraint, not a detection hint.
    const standalone = validHints.length === 1 ? validHints[0]
      : validHints.length === 0 && excludedHints.length === 1
        ? getLanguageCapability(excludedHints[0])?.code : undefined;
    // Keep the multilingual decoder for Telugu and Kannada in auto mode:
    // it preserved more words in our short-utterance benchmark.
    if (standalone && !["te", "kn"].includes(standalone)) {
      const mono = buildDeepgramUploadConfig({
        ...options, recognitionMode: "fixed", language: standalone, codeSwitchEnglish: false,
      });
      return { ...mono, recognitionMode: "auto", excludedHints: validHints.length ? excludedHints : [] };
    }
    if (!validHints.length && excludedHints.length) {
      throw new BadRequestError("Select one standalone language or supported multilingual languages.", "UNSUPPORTED_LANGUAGE");
    }

    // Only retry a bilingual pair if there is one unambiguous non-English target.
    const other = validHints.filter((code) => code !== "en");
    let fallbackUploadUrl: string | null = null;
    if (validHints.length <= 2 && other.length === 1 && other[0]) {
      const strict = buildBaseListenParams(options.autoPunctuation, keyterms);
      strict.set("language", other[0]);
      fallbackUploadUrl = `${DEEPGRAM_LISTEN_URL}?${strict}`;
    }

    params.set("language", "multi");
    for (const hint of validHints) {
      params.append(
        "language_hint",
        hint === "en" && options.indianEnglishAccent ? "en-IN" : hint,
      );
    }

    return {
      uploadUrl: `${DEEPGRAM_LISTEN_URL}?${params.toString()}`,
      fallbackUploadUrl,
      allowedLanguages: validHints,
      model: "nova-3",
      recognitionMode: "auto",
      language: "multi",
      deepgramLanguage: "multi",
      languageHints: validHints,
      excludedHints,
      codeSwitchActive: true,
      keyterms,
      smartFormat: options.autoPunctuation,
      numerals: options.autoPunctuation,
      punctuate: options.autoPunctuation,
    };
  }

  const capability = resolveFixedLanguageOrThrow(rawLang);
  const enableCodeSwitch =
    options.codeSwitchEnglish !== false && capability.supportsEnglishCodeSwitching;

  if (enableCodeSwitch) {
    const enHint = options.indianEnglishAccent ? "en-IN" : "en";
    params.set("language", "multi");
    params.append("language_hint", capability.code);
    params.append("language_hint", enHint);

    const strictParams = buildBaseListenParams(options.autoPunctuation, keyterms);
    strictParams.set("language", capability.code);

    return {
      uploadUrl: `${DEEPGRAM_LISTEN_URL}?${params.toString()}`,
      fallbackUploadUrl: `${DEEPGRAM_LISTEN_URL}?${strictParams.toString()}`,
      allowedLanguages: [capability.code, "en"],
      model: "nova-3",
      recognitionMode: "fixed",
      language: capability.code,
      deepgramLanguage: "multi",
      languageHints: [capability.code, enHint],
      excludedHints: [],
      codeSwitchActive: true,
      keyterms,
      smartFormat: options.autoPunctuation,
      numerals: options.autoPunctuation,
      punctuate: options.autoPunctuation,
    };
  }

  const resolvedMonoLang =
    capability.code === "en" && options.indianEnglishAccent ? "en-IN" : capability.code;
  params.set("language", resolvedMonoLang);

  return {
    uploadUrl: `${DEEPGRAM_LISTEN_URL}?${params.toString()}`,
    fallbackUploadUrl: null,
    allowedLanguages: [capability.code],
    model: "nova-3",
    recognitionMode: "fixed",
    language: capability.code,
    deepgramLanguage: resolvedMonoLang,
    languageHints: [],
    excludedHints: [],
    codeSwitchActive: false,
    keyterms,
    smartFormat: options.autoPunctuation,
    numerals: options.autoPunctuation,
    punctuate: options.autoPunctuation,
  };
}

/**
 * Optionally verifies a completed Deepgram request's actual server-measured
 * audio duration when DEEPGRAM_PROJECT_ID is configured.
 */
export async function verifyDeepgramRequestDuration(
  requestId: string,
): Promise<{ verifiedDurationSeconds: number } | null> {
  const projectId = getOptionalEnv("DEEPGRAM_PROJECT_ID");
  if (!projectId) {
    return null;
  }

  const url = `https://api.deepgram.com/v1/projects/${encodeURIComponent(projectId)}/requests/${encodeURIComponent(requestId)}`;

  try {
    const response = await deepgramRequest(url, { method: "GET" });

    if (!response.ok) {
      return null;
    }

    const data = (await response.json()) as {
      response?: {
        details?: {
          duration?: number;
        };
      };
    };

    const duration = data.response?.details?.duration;
    if (typeof duration === "number" && Number.isFinite(duration) && duration >= 0) {
      return { verifiedDurationSeconds: Math.ceil(duration) };
    }
    return null;
  } catch {
    return null;
  }
}
