import { describe, expect, it, vi } from "vitest";
import { getPlanConfig } from "@/lib/utils/env";
import { allowanceWindow } from "@/lib/services/usage.service";
import { mapPlaySubscriptionState, parsePlaySubscription } from "@/lib/google-play/service";
import { verifySubscriptionSchema } from "@/lib/validation/schemas";
import { clearRateLimitBuckets, enforceRateLimit } from "@/lib/utils/rate-limit";
import { RateLimitError } from "@/lib/errors/api-error";

describe("subscription mapping and rate limiting", () => {
  it("maps Google Play subscription v2 states accurately", () => {
    expect(mapPlaySubscriptionState("SUBSCRIPTION_STATE_ACTIVE")).toBe("active");
    expect(mapPlaySubscriptionState("SUBSCRIPTION_STATE_CANCELED")).toBe("canceled");
    expect(mapPlaySubscriptionState("SUBSCRIPTION_STATE_IN_GRACE_PERIOD")).toBe(
      "in_grace_period",
    );
    expect(mapPlaySubscriptionState("SUBSCRIPTION_STATE_ON_HOLD")).toBe("on_hold");
    expect(mapPlaySubscriptionState("SUBSCRIPTION_STATE_PAUSED")).toBe("paused");
    expect(mapPlaySubscriptionState("SUBSCRIPTION_STATE_EXPIRED")).toBe("expired");
    expect(mapPlaySubscriptionState(undefined)).toBe("expired");
  });

  it("rejects invalid subscription verification payloads", () => {
    expect(() =>
      verifySubscriptionSchema.parse({ productId: "", purchaseToken: "short" }),
    ).toThrow();
  });

  it("enforces sliding window rate limits", () => {
    clearRateLimitBuckets();
    enforceRateLimit("test-key", 2, 10_000);
    enforceRateLimit("test-key", 2, 10_000);
    expect(() => enforceRateLimit("test-key", 2, 10_000)).toThrow(RateLimitError);
  });
});

describe("Play product validation and billing windows", () => {
  const options = {productId: "monthly", purchaseToken: "sample-purchase"};
  const play = {
    startTime: "2026-01-31T10:00:00Z", subscriptionState: "SUBSCRIPTION_STATE_ACTIVE",
    lineItems: [{productId:"monthly", expiryTime:"2027-01-31T10:00:00Z"}],
  };
  it("requires a matching item and valid dates", () => {
    expect(() => parsePlaySubscription({...play, lineItems: [{}]}, options)).toThrow();
    expect(() => parsePlaySubscription({...play, startTime: "invalid"}, options)).toThrow();
    expect(() => parsePlaySubscription(play, {...options, productId:"annual"})).toThrow();
    expect(parsePlaySubscription(play, options).status).toBe("active");
  });
  it("resets annual credits monthly and handles short months and expiry", () => {
    const start = new Date(play.startTime);
    const end = new Date(play.lineItems[0]!.expiryTime);
    const feb = allowanceWindow(start, end, new Date("2026-02-28T10:00:00Z"));
    expect(feb.periodStart.toISOString()).toBe("2026-02-28T10:00:00.000Z");
    expect(feb.periodEnd.toISOString()).toBe("2026-03-31T10:00:00.000Z");
    const early = new Date("2026-03-05T00:00:00Z");
    expect(allowanceWindow(start, early, feb.periodStart).periodEnd).toEqual(early);
  });
  it("gates Max on configuration and assigns 200 monthly minutes", () => {
    vi.stubEnv("MAX_PLAN_PRODUCT_ID", "");
    vi.stubEnv("MAX_PLAN_MONTHLY_MINUTES", "200");
    try {
      expect(getPlanConfig().paidProductIds).toHaveLength(1);
      vi.stubEnv("MAX_PLAN_PRODUCT_ID", "max_test_yearly");
      expect(getPlanConfig().maxMonthlyMinutes).toBe(200);
      expect(getPlanConfig().paidProductIds).toContain("max_test_yearly");
      vi.stubEnv("MAX_PLAN_PRODUCT_ID", getPlanConfig().proProductId);
      expect(getPlanConfig().maxProductId).toBe("");
    } finally {
      vi.unstubAllEnvs();
    }
  });
  it("only publishes distinct paid products", () => {
    const { paidProductIds, freeProductId } = getPlanConfig();
    expect(paidProductIds).not.toContain(freeProductId);
    expect(new Set(paidProductIds).size).toBe(paidProductIds.length);
  });
});
