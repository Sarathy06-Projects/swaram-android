import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { grantDeepgramTemporaryToken, verifyDeepgramRequestDuration } from "@/lib/deepgram/service";
import { POST } from "@/app/api/transcription/authorize/route";

vi.mock("@/lib/services/subscription.service", () => ({ refreshPlayEntitlements: async () => {} }));
const mockUsage = vi.hoisted(() => vi.fn());
vi.mock("@/lib/services/usage.service", () => ({ getOrCreateCurrentUsagePeriod: mockUsage }));
vi.mock("@/lib/auth/session", () => ({ requireAuth: async () => ({ userId: "test" }) }));
vi.mock("@/lib/database/client", () => ({
  getDb: () => ({
    select: () => ({ from: () => ({ where: () => ({ limit: async () => [] }) }) }),
    insert: () => ({ values: () => ({ returning: async () => [{ id: "job" }] }) }),
  }),
}));

const mockFetch = vi.fn();
const fixture = { access_token: "test.jwt.fixture", expires_in: 30 };
const authorize = (body = "{}") =>
  POST(new Request("https://example.invalid/api/transcription/authorize", { method: "POST", body }));

describe("Deepgram grant handling", () => {
  beforeEach(() => {
    vi.stubEnv("DEEPGRAM_API_KEY", "fixture-only");
    vi.stubEnv("DEEPGRAM_PROJECT_ID", "fixture-project");
    vi.stubGlobal("fetch", mockFetch);
    mockUsage.mockResolvedValue({
      period: { allocatedSeconds: 120, consumedSeconds: 0 },
      entitlement: { productId: "free" },
    });
  });

  afterEach(() => {
    vi.unstubAllGlobals();
    vi.unstubAllEnvs();
    vi.resetAllMocks();
  });

  it("returns only the temporary grant with no-store headers", async () => {
    mockFetch.mockResolvedValueOnce(Response.json(fixture));
    const response = await authorize();
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toContain("no-store");
    const payload = await response.json();
    expect(payload.accessToken).toBe(fixture.access_token);
    expect(JSON.stringify(payload)).not.toContain("fixture-only");
    expect(mockFetch).toHaveBeenCalledWith("https://api.deepgram.com/v1/auth/grant",
      expect.objectContaining({
        redirect: "error", cache: "no-store", body: JSON.stringify({ ttl_seconds: 30 }),
      }));
  });

  it("does not issue credentials for invalid or exhausted requests", async () => {
    expect((await authorize("invalid")).status).toBe(400);
    mockUsage.mockResolvedValueOnce({
      period: { allocatedSeconds: 120, consumedSeconds: 120 }, entitlement: {},
    });
    const response = await authorize();
    expect(response.status).toBe(402);
    expect(response.headers.get("cache-control")).toContain("no-store");
    expect(mockFetch).not.toHaveBeenCalled();
  });

  it("requires a server key and rejects malformed or overlong grants", async () => {
    for (const data of [{ ...fixture, expires_in: 1800 }, { ...fixture, access_token: "invalid" }]) {
      mockFetch.mockResolvedValueOnce(Response.json(data));
      await expect(grantDeepgramTemporaryToken()).rejects.toMatchObject({ code: "DEEPGRAM_INVALID_RESPONSE" });
    }
    vi.stubEnv("DEEPGRAM_API_KEY", "");
    await expect(grantDeepgramTemporaryToken()).rejects.toMatchObject({ code: "DEEPGRAM_UNAVAILABLE" });
    expect(mockFetch).toHaveBeenCalledTimes(2);
  });

  it("also prevents caching and redirects during duration verification", async () => {
    mockFetch.mockResolvedValueOnce(Response.json({ response: { details: { duration: 2 } } }));
    await verifyDeepgramRequestDuration("request-id");
    expect(mockFetch).toHaveBeenCalledWith(
      "https://api.deepgram.com/v1/projects/fixture-project/requests/request-id",
      expect.objectContaining({ redirect: "error", cache: "no-store" }),
    );
  });
});
