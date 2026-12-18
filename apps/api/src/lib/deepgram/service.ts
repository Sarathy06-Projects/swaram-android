import "server-only";
import { UpstreamError } from "@/lib/errors/api-error";
import { getOptionalEnv, requireEnv } from "@/lib/utils/env";

const DEEPGRAM_AUTH_GRANT_URL = "https://api.deepgram.com/v1/auth/grant";
export { buildDeepgramUploadConfig, type DeepgramPrerecordedConfig } from "./configuration";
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
