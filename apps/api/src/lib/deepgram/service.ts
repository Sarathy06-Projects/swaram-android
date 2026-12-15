import { UpstreamError } from "@/lib/errors/api-error";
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
  model: string;
  language: string;
  smartFormat: boolean;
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

export function buildDeepgramUploadConfig(options: {
  language: string;
  autoPunctuation: boolean;
}): DeepgramPrerecordedConfig {
  const language = options.language || "multi";
  const params = new URLSearchParams({
    model: "nova-3",
    language,
    smart_format: "true",
    punctuate: options.autoPunctuation ? "true" : "false",
  });

  return {
    uploadUrl: `${DEEPGRAM_LISTEN_URL}?${params.toString()}`,
    model: "nova-3",
    language,
    smartFormat: true,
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
