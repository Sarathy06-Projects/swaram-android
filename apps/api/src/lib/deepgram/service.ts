import "server-only";
import { BadRequestError, UpstreamError } from "@/lib/errors/api-error";
import {
  resolveRecognition,
  sanitizeCustomKeyterms,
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

  const recognition = resolveRecognition(inferredMode, rawLang,
    options.preferredLanguageHints ?? [], options.indianEnglishAccent);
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
