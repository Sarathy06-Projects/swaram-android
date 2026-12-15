import { describe, expect, it } from "vitest";
import { mapPlaySubscriptionState } from "@/lib/google-play/service";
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
