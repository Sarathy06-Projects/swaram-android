import { RateLimitError } from "@/lib/errors/api-error";

interface Bucket {
  count: number;
  resetAt: number;
}

const buckets = new Map<string, Bucket>();

/**
 * Sliding-window per-instance rate limiter.
 * Prevents abuse on serverless endpoints without requiring external Redis infrastructure.
 */
export function enforceRateLimit(
  key: string,
  maxRequests: number,
  windowMs: number,
): void {
  const now = Date.now();
  const existing = buckets.get(key);

  if (!existing || existing.resetAt <= now) {
    buckets.set(key, { count: 1, resetAt: now + windowMs });
    return;
  }

  if (existing.count >= maxRequests) {
    const retryAfterSeconds = Math.max(1, Math.ceil((existing.resetAt - now) / 1000));
    throw new RateLimitError(retryAfterSeconds);
  }

  existing.count += 1;
}

export function clearRateLimitBuckets(): void {
  buckets.clear();
}
