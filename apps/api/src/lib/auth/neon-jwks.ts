import { createRemoteJWKSet, jwtVerify } from "jose";

let cachedJwks: ReturnType<typeof createRemoteJWKSet> | null = null;

export async function verifyNeonAuthToken(token: string) {
  const jwksUrl = process.env.NEON_AUTH_JWKS_URL?.trim();
  const baseUrl = process.env.NEON_AUTH_BASE_URL?.trim();
  if (!jwksUrl || !baseUrl) {
    return null;
  }

  if (!cachedJwks) {
    cachedJwks = createRemoteJWKSet(new URL(jwksUrl));
  }

  const issuer = new URL(baseUrl).origin;
  const { payload } = await jwtVerify(token, cachedJwks, { issuer });
  if (!payload.sub || typeof payload.email !== "string") {
    return null;
  }
  return {
    subject: payload.sub,
    email: payload.email,
  };
}
