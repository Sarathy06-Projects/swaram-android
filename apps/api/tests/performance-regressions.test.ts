import { afterEach, describe, expect, it, vi } from "vitest";
import { ensureDefaultProducts } from "@/lib/services/usage.service";
import { enforceRateLimit, clearRateLimitBuckets } from "@/lib/utils/rate-limit";
import { handleApiError, RateLimitError } from "@/lib/errors/api-error";

describe("load-related correctness", () => {
  afterEach(() => { vi.useRealTimers(); clearRateLimitBuckets(); });

  it("starts a new rate-limit window after expiry", () => {
    vi.useFakeTimers();
    enforceRateLimit("user", 1, 1000);
    expect(() => enforceRateLimit("user", 1, 1000)).toThrow(RateLimitError);
    vi.advanceTimersByTime(1000);
    expect(() => enforceRateLimit("user", 1, 1000)).not.toThrow();
  });

  it("bounds rate-limit memory without discarding active limits", () => {
    vi.useFakeTimers();
    for (let i = 0; i < 10_000; i++) enforceRateLimit(`user:${i}`, 1, 60_000);
    expect(() => enforceRateLimit("overflow", 1, 60_000)).toThrow(RateLimitError);
    expect(() => enforceRateLimit("user:0", 1, 60_000)).toThrow(RateLimitError);
    vi.advanceTimersByTime(60_000);
    expect(() => enforceRateLimit("overflow", 1, 60_000)).not.toThrow();
  });

  it("coalesces product seeds per database and retries failed seeds", async () => {
    const insert = vi.fn().mockRejectedValueOnce(new Error("rollback")).mockResolvedValue(undefined);
    const db = { insert: () => ({ values: () => ({ onConflictDoNothing: insert }) }) } as never;
    await expect(ensureDefaultProducts(db)).rejects.toThrow("rollback");
    await Promise.all(Array.from({ length: 50 }, () => ensureDefaultProducts(db)));
    expect(insert).toHaveBeenCalledTimes(2);
    const anotherInsert = vi.fn().mockResolvedValue(undefined);
    const anotherDb = { insert: () => ({ values: () => ({ onConflictDoNothing: anotherInsert }) }) } as never;
    await ensureDefaultProducts(anotherDb);
    expect(anotherInsert).toHaveBeenCalledOnce();
  });

  it("returns 400 for malformed JSON without leaking parser details", async () => {
    const response = handleApiError(new SyntaxError("private payload"));
    expect(response.status).toBe(400);
    expect(await response.text()).not.toContain("private payload");
  });
});
