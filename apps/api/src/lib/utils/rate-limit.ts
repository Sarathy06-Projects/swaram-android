import { RateLimitError } from "@/lib/errors/api-error";

interface Bucket {
  count: number;
  resetAt: number;
}

const buckets = new Map<string, Bucket>();
const MAX_BUCKETS = 10_000;
let nextSweepAt = 0;

/**
 * Fixed-window per-instance rate limiter with bounded memory.
 * Prevents abuse on serverless endpoints without requiring external Redis infrastructure.
 */
export function enforceRateLimit(
  key: string,
  maxRequests: number,
  windowMs: number,
): void {
  const now = Date.now();
  if (now >= nextSweepAt) {
    for (const [bucketKey, bucket] of buckets) {
      if (bucket.resetAt <= now) buckets.delete(bucketKey);
    }
    nextSweepAt = now + 60_000;
  }
  const existing = buckets.get(key);

  if (!existing || existing.resetAt <= now) {
    // Keep active limits intact under high-cardinality traffic.
    if (!existing && buckets.size >= MAX_BUCKETS) throw new RateLimitError(60);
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
  nextSweepAt = 0;
}
