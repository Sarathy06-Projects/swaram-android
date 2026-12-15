import { SignJWT, jwtVerify } from "jose";
import type { NextRequest } from "next/server";
import { eq } from "drizzle-orm";
import { verifyNeonAuthToken } from "@/lib/auth/neon-jwks";
import { getDb } from "@/lib/database/client";
import { users } from "@/lib/database/schema";
import { UnauthorizedError } from "@/lib/errors/api-error";
import { requireEnv } from "@/lib/utils/env";

const SESSION_ISSUER = "svaram-api";
const SESSION_AUDIENCE = "svaram-mobile";
const DEFAULT_SESSION_TTL_SECONDS = 60 * 60 * 24 * 14; // 14 days

export interface SessionClaims {
  userId: string;
  email: string;
}

function getSecretKey(): Uint8Array {
  const secret = requireEnv("APP_SESSION_SECRET");
  if (secret.length < 32) {
    throw new Error("APP_SESSION_SECRET must be at least 32 characters long");
  }
  return new TextEncoder().encode(secret);
}

export async function issueSessionToken(
  claims: SessionClaims,
  ttlSeconds = DEFAULT_SESSION_TTL_SECONDS,
): Promise<{ token: string; expiresAt: string }> {
  const now = Math.floor(Date.now() / 1000);
  const exp = now + ttlSeconds;

  const token = await new SignJWT({ email: claims.email })
    .setProtectedHeader({ alg: "HS256" })
    .setSubject(claims.userId)
    .setIssuer(SESSION_ISSUER)
    .setAudience(SESSION_AUDIENCE)
    .setIssuedAt(now)
    .setExpirationTime(exp)
    .sign(getSecretKey());

  return {
    token,
    expiresAt: new Date(exp * 1000).toISOString(),
  };
}

export async function verifySessionToken(token: string): Promise<SessionClaims> {
  try {
    const { payload } = await jwtVerify(token, getSecretKey(), {
      issuer: SESSION_ISSUER,
      audience: SESSION_AUDIENCE,
    });

    if (!payload.sub || typeof payload.email !== "string") {
      throw new UnauthorizedError("Malformed session token", "INVALID_SESSION");
    }

    return {
      userId: payload.sub,
      email: payload.email,
    };
  } catch (error) {
    // Also accept valid Neon Auth EdDSA JWTs when NEON_AUTH_JWKS_URL is configured.
    try {
      const neonClaims = await verifyNeonAuthToken(token);
      if (neonClaims) {
        const db = getDb();
        const [user] = await db
          .select()
          .from(users)
          .where(eq(users.googleSubject, neonClaims.subject))
          .limit(1);
        if (user) {
          return { userId: user.id, email: user.email };
        }
      }
    } catch {
      // Fall through to INVALID_SESSION
    }

    if (error instanceof UnauthorizedError) {
      throw error;
    }
    throw new UnauthorizedError("Invalid or expired session token", "INVALID_SESSION");
  }
}

export async function requireAuth(request: NextRequest | Request): Promise<SessionClaims> {
  const authHeader = request.headers.get("authorization");
  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    throw new UnauthorizedError("Missing Bearer authorization header", "MISSING_AUTH");
  }

  const token = authHeader.slice("Bearer ".length).trim();
  if (!token) {
    throw new UnauthorizedError("Empty Bearer token", "MISSING_AUTH");
  }

  return verifySessionToken(token);
}
