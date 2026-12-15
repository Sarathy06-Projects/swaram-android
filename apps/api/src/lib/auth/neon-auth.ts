import { createNeonAuth } from "@neon/auth/next/server";
import { requireEnv } from "@/lib/utils/env";

let cachedNeonAuth: ReturnType<typeof createNeonAuth> | null = null;

export function getNeonAuth() {
  if (!cachedNeonAuth) {
    cachedNeonAuth = createNeonAuth({
      baseUrl: requireEnv("NEON_AUTH_BASE_URL"),
      cookies: {
        secret: requireEnv("NEON_AUTH_COOKIE_SECRET"),
      },
    });
  }
  return cachedNeonAuth;
}
