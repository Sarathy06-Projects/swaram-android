import { beforeEach, describe, expect, it } from "vitest";
import { issueSessionToken, requireAuth, verifySessionToken } from "@/lib/auth/session";
import { UnauthorizedError } from "@/lib/errors/api-error";

describe("session token lifecycle", () => {
  beforeEach(() => {
    process.env.APP_SESSION_SECRET = "0123456789abcdef0123456789abcdef0123456789abcdef";
  });

  it("issues and verifies a valid session token", async () => {
    const { token, expiresAt } = await issueSessionToken({
      userId: "user-123",
      email: "asha@example.com",
    });

    expect(token).toBeTruthy();
    expect(new Date(expiresAt).getTime()).toBeGreaterThan(Date.now());

    const claims = await verifySessionToken(token);
    expect(claims).toEqual({
      userId: "user-123",
      email: "asha@example.com",
    });
  });

  it("rejects missing or invalid Bearer headers", async () => {
    const noHeaderReq = new Request("https://api.svaram.app/api/usage");
    await expect(requireAuth(noHeaderReq)).rejects.toThrow(UnauthorizedError);

    const badTokenReq = new Request("https://api.svaram.app/api/usage", {
      headers: { Authorization: "Bearer invalid.jwt.token" },
    });
    await expect(requireAuth(badTokenReq)).rejects.toThrow(UnauthorizedError);
  });
});
