import { describe, expect, it, vi, beforeEach } from "vitest";
import { verifyGoogleAccessToken, verifyGoogleIdToken } from "@/lib/auth/google";
import { UnauthorizedError } from "@/lib/errors/api-error";

describe("verifyGoogleIdToken", () => {
  beforeEach(() => {
    process.env.GOOGLE_CLIENT_ID = "test-google-client-id.apps.googleusercontent.com";
  });

  it("returns verified identity for a valid Google token", async () => {
    const mockClient = {
      verifyIdToken: vi.fn().mockResolvedValue({
        getPayload: () => ({
          iss: "https://accounts.google.com",
          aud: "test-google-client-id.apps.googleusercontent.com",
          exp: Math.floor(Date.now() / 1000) + 3600,
          sub: "google-sub-123",
          email: "user@example.com",
          email_verified: true,
          name: "Asha",
          picture: "https://example.com/avatar.png",
        }),
      }),
    } as never;

    const identity = await verifyGoogleIdToken("valid-token", mockClient);
    expect(identity).toEqual({
      subject: "google-sub-123",
      email: "user@example.com",
      displayName: "Asha",
      avatarUrl: "https://example.com/avatar.png",
    });
  });

  it("rejects tokens with invalid issuer", async () => {
    const mockClient = {
      verifyIdToken: vi.fn().mockResolvedValue({
        getPayload: () => ({
          iss: "https://evil.example.com",
          aud: "test-google-client-id.apps.googleusercontent.com",
          exp: Math.floor(Date.now() / 1000) + 3600,
          sub: "google-sub-123",
          email: "user@example.com",
          email_verified: true,
        }),
      }),
    } as never;

    await expect(verifyGoogleIdToken("bad-iss", mockClient)).rejects.toThrow(
      UnauthorizedError,
    );
  });

  it("rejects tokens with mismatched audience", async () => {
    const mockClient = {
      verifyIdToken: vi.fn().mockResolvedValue({
        getPayload: () => ({
          iss: "https://accounts.google.com",
          aud: "other-client-id",
          exp: Math.floor(Date.now() / 1000) + 3600,
          sub: "google-sub-123",
          email: "user@example.com",
          email_verified: true,
        }),
      }),
    } as never;

    await expect(verifyGoogleIdToken("bad-aud", mockClient)).rejects.toThrow(
      UnauthorizedError,
    );
  });

  it("rejects expired tokens and unverified emails", async () => {
    const expiredClient = {
      verifyIdToken: vi.fn().mockResolvedValue({
        getPayload: () => ({
          iss: "https://accounts.google.com",
          aud: "test-google-client-id.apps.googleusercontent.com",
          exp: Math.floor(Date.now() / 1000) - 10,
          sub: "google-sub-123",
          email: "user@example.com",
          email_verified: true,
        }),
      }),
    } as never;

    await expect(verifyGoogleIdToken("expired", expiredClient)).rejects.toThrow(
      UnauthorizedError,
    );

    const unverifiedClient = {
      verifyIdToken: vi.fn().mockResolvedValue({
        getPayload: () => ({
          iss: "https://accounts.google.com",
          aud: "test-google-client-id.apps.googleusercontent.com",
          exp: Math.floor(Date.now() / 1000) + 3600,
          sub: "google-sub-123",
          email: "user@example.com",
          email_verified: false,
        }),
      }),
    } as never;

    await expect(verifyGoogleIdToken("unverified", unverifiedClient)).rejects.toThrow(
      UnauthorizedError,
    );
  });

  it("verifies Android Google access token against GOOGLE_ANDROID_CLIENT_ID", async () => {
    process.env.GOOGLE_ANDROID_CLIENT_ID =
      "938279561838-ude6vb6pgt0cpre368u33bdlvmvp94t0.apps.googleusercontent.com";

    const mockFetch = vi.fn(async (input: RequestInfo | URL) => {
      const url = String(input);
      if (url.includes("tokeninfo")) {
        return new Response(
          JSON.stringify({
            azp: "938279561838-ude6vb6pgt0cpre368u33bdlvmvp94t0.apps.googleusercontent.com",
            sub: "google-android-sub",
            email: "sarathy@example.com",
            email_verified: "true",
            expires_in: "3500",
          }),
          { status: 200 },
        );
      }
      return new Response(
        JSON.stringify({
          sub: "google-android-sub",
          name: "Sarathy",
          picture: "https://example.com/pic.png",
        }),
        { status: 200 },
      );
    }) as unknown as typeof fetch;

    const identity = await verifyGoogleAccessToken("android-access-token", mockFetch);
    expect(identity).toEqual({
      subject: "google-android-sub",
      email: "sarathy@example.com",
      displayName: "Sarathy",
      avatarUrl: "https://example.com/pic.png",
    });
  });

  it("rejects Google access token issued to unknown client ID", async () => {
    process.env.GOOGLE_ANDROID_CLIENT_ID =
      "938279561838-ude6vb6pgt0cpre368u33bdlvmvp94t0.apps.googleusercontent.com";
    process.env.GOOGLE_CLIENT_ID = "";

    const mockFetch = vi.fn(async () =>
      new Response(
        JSON.stringify({
          azp: "other-untrusted-client.apps.googleusercontent.com",
          sub: "google-sub",
          email: "user@example.com",
          email_verified: "true",
          expires_in: "3500",
        }),
        { status: 200 },
      ),
    ) as unknown as typeof fetch;

    await expect(
      verifyGoogleAccessToken("wrong-client-access-token", mockFetch),
    ).rejects.toThrow(UnauthorizedError);
  });
});
