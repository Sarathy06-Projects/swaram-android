import { UpstreamError } from "@/lib/errors/api-error";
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
export async function grantDeepgramTemporaryToken(
  ttlSeconds = 120,
  fetchImpl: typeof fetch = fetch,
): Promise<DeepgramGrantResult> {
  const apiKey = requireEnv("DEEPGRAM_API_KEY");
  const clampedTtl = Math.max(30, Math.min(3600, Math.floor(ttlSeconds)));

  let lastError: unknown;
  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const response = await fetchImpl(DEEPGRAM_AUTH_GRANT_URL, {
        method: "POST",
        headers: {
          Authorization: `Token ${apiKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ ttl_seconds: clampedTtl }),
        signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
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

      if (!data.access_token || typeof data.expires_in !== "number") {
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
      lastError = error;
      if (error instanceof UpstreamError) {
        throw error;
      }
    }
  }

  throw new UpstreamError(
    lastError instanceof Error ? "Unable to reach Deepgram auth service" : "Deepgram error",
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
    if (validHints.length === 0 && excludedHints.length === 1) {
      const standalone = getLanguageCapability(excludedHints[0]);
      if (standalone && standalone.supportsNova3Monolingual) {
        params.set("language", standalone.code);
        return {
          uploadUrl: `${DEEPGRAM_LISTEN_URL}?${params.toString()}`,
          fallbackUploadUrl: null,
          allowedLanguages: [standalone.code],
          model: "nova-3",
          recognitionMode: "auto",
          language: standalone.code,
          deepgramLanguage: standalone.code,
          languageHints: [],
          excludedHints: [],
          codeSwitchActive: false,
          keyterms,
          smartFormat: options.autoPunctuation,
          numerals: options.autoPunctuation,
          punctuate: options.autoPunctuation,
        };
      }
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
      fallbackUploadUrl: null,
      allowedLanguages: [],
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
  fetchImpl: typeof fetch = fetch,
): Promise<{ verifiedDurationSeconds: number } | null> {
  const projectId = getOptionalEnv("DEEPGRAM_PROJECT_ID");
  if (!projectId) {
    return null;
  }

  const apiKey = requireEnv("DEEPGRAM_API_KEY");
  const url = `https://api.deepgram.com/v1/projects/${encodeURIComponent(projectId)}/requests/${encodeURIComponent(requestId)}`;

  try {
    const response = await fetchImpl(url, {
      method: "GET",
      headers: {
        Authorization: `Token ${apiKey}`,
      },
      signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
    });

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
