import { OAuth2Client } from "google-auth-library";
import { UnauthorizedError } from "@/lib/errors/api-error";
import { getOptionalEnv, requireEnv } from "@/lib/utils/env";

export interface VerifiedGoogleIdentity {
  subject: string;
  email: string;
  displayName: string | null;
  avatarUrl: string | null;
}

const VALID_ISSUERS = new Set(["https://accounts.google.com", "accounts.google.com"]);
const GOOGLE_TOKENINFO_URL = "https://oauth2.googleapis.com/tokeninfo";
const GOOGLE_USERINFO_URL = "https://openidconnect.googleapis.com/v1/userinfo";

let oauthClient: OAuth2Client | null = null;

function getOAuthClient(): OAuth2Client {
  if (!oauthClient) {
    oauthClient = new OAuth2Client();
  }
  return oauthClient;
}

function getAllowedGoogleClientIds(): string[] {
  const ids = [
    getOptionalEnv("GOOGLE_CLIENT_ID"),
    getOptionalEnv("GOOGLE_ANDROID_CLIENT_ID"),
  ].filter(Boolean);
  return [...new Set(ids)];
}

/**
 * Verifies a Google ID token against Google's public JWKS and enforces
 * issuer, audience, expiry, email verification, and subject presence.
 */
export async function verifyGoogleIdToken(
  idToken: string,
  client = getOAuthClient(),
): Promise<VerifiedGoogleIdentity> {
  const audience = requireEnv("GOOGLE_CLIENT_ID");

  let payload;
  try {
    const ticket = await client.verifyIdToken({
      idToken,
      audience,
    });
    payload = ticket.getPayload();
  } catch {
    throw new UnauthorizedError("Invalid or expired Google ID token", "INVALID_GOOGLE_TOKEN");
  }

  if (!payload) {
    throw new UnauthorizedError("Empty Google ID token payload", "INVALID_GOOGLE_TOKEN");
  }

  if (!payload.iss || !VALID_ISSUERS.has(payload.iss)) {
    throw new UnauthorizedError("Invalid Google token issuer", "INVALID_GOOGLE_TOKEN");
  }

  if (payload.aud !== audience) {
    throw new UnauthorizedError("Google token audience mismatch", "INVALID_GOOGLE_TOKEN");
  }

  const nowSeconds = Math.floor(Date.now() / 1000);
  if (!payload.exp || payload.exp <= nowSeconds) {
    throw new UnauthorizedError("Google ID token has expired", "EXPIRED_GOOGLE_TOKEN");
  }

  if (!payload.sub || !payload.email || !payload.email_verified) {
    throw new UnauthorizedError(
      "Google account must have a verified email and subject",
      "UNVERIFIED_GOOGLE_ACCOUNT",
    );
  }

  return {
    subject: payload.sub,
    email: payload.email,
    displayName: payload.name ?? null,
    avatarUrl: payload.picture ?? null,
  };
}

/**
 * Verifies a Google OAuth access token obtained from an installed Android OAuth
 * client via Google's official tokeninfo and OpenID userinfo endpoints.
 */
export async function verifyGoogleAccessToken(
  accessToken: string,
  fetchImpl: typeof fetch = fetch,
): Promise<VerifiedGoogleIdentity> {
  const allowedClientIds = getAllowedGoogleClientIds();
  if (allowedClientIds.length === 0) {
    throw new Error(
      "Missing Google OAuth client configuration (GOOGLE_ANDROID_CLIENT_ID or GOOGLE_CLIENT_ID)",
    );
  }

  let tokenInfoRes: Response;
  try {
    tokenInfoRes = await fetchImpl(
      `${GOOGLE_TOKENINFO_URL}?access_token=${encodeURIComponent(accessToken)}`,
      {
        method: "GET",
        signal: AbortSignal.timeout(8000),
      },
    );
  } catch {
    throw new UnauthorizedError("Unable to verify Google access token", "GOOGLE_VERIFY_FAILED");
  }

  if (!tokenInfoRes.ok) {
    throw new UnauthorizedError("Invalid or expired Google access token", "INVALID_GOOGLE_TOKEN");
  }

  const info = (await tokenInfoRes.json()) as {
    azp?: string;
    aud?: string;
    sub?: string;
    email?: string;
    email_verified?: string | boolean;
    expires_in?: string | number;
  };

  const tokenClientId = info.azp || info.aud || "";
  if (!allowedClientIds.includes(tokenClientId)) {
    throw new UnauthorizedError("Google token client mismatch", "INVALID_GOOGLE_TOKEN");
  }

  const expiresIn = Number(info.expires_in ?? 0);
  if (!Number.isFinite(expiresIn) || expiresIn <= 0) {
    throw new UnauthorizedError("Google access token has expired", "EXPIRED_GOOGLE_TOKEN");
  }

  const emailVerified =
    info.email_verified === true || info.email_verified === "true";
  if (!info.sub || !info.email || !emailVerified) {
    throw new UnauthorizedError(
      "Google account must have a verified email and subject",
      "UNVERIFIED_GOOGLE_ACCOUNT",
    );
  }

  let displayName: string | null = null;
  let avatarUrl: string | null = null;
  try {
    const profileRes = await fetchImpl(GOOGLE_USERINFO_URL, {
      method: "GET",
      headers: { Authorization: `Bearer ${accessToken}` },
      signal: AbortSignal.timeout(6000),
    });
    if (profileRes.ok) {
      const profile = (await profileRes.json()) as {
        sub?: string;
        name?: string;
        picture?: string;
      };
      if (!profile.sub || profile.sub === info.sub) {
        displayName = profile.name ?? null;
        avatarUrl = profile.picture ?? null;
      }
    }
  } catch {
    // Non-fatal: verified subject and email come from tokeninfo
  }

  return {
    subject: info.sub,
    email: info.email,
    displayName,
    avatarUrl,
  };
}

export async function verifyGoogleCredentials(input: {
  idToken?: string;
  accessToken?: string;
}): Promise<VerifiedGoogleIdentity> {
  if (input.idToken && getOptionalEnv("GOOGLE_CLIENT_ID")) {
    return verifyGoogleIdToken(input.idToken);
  }
  if (input.accessToken) {
    return verifyGoogleAccessToken(input.accessToken);
  }
  if (input.idToken) {
    return verifyGoogleIdToken(input.idToken);
  }
  throw new UnauthorizedError("Missing Google credentials", "INVALID_GOOGLE_TOKEN");
}
