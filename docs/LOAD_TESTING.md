# Load testing and capacity measurement

Prepared January 1, 2027. Production stress traffic has not been authorized for a time window and has not been sent. The user requested a coordinated, bounded window because production is the only environment.

## Proposed first production window

Reserve 10 minutes outside peak usage. Test traffic runs for 90 seconds plus preflight and request draining. Use five dedicated, distinct test accounts. Deploy and smoke-check the reviewed API changes first; identify the exact deployment in the results. An existing production deployment would measure its currently deployed code, not these workspace changes.

| Setting | First run |
| --- | --- |
| Scenario | Authenticated dashboard: usage, history page 1, preferences, notifications |
| Concurrent virtual users | 1, then 2, then 5 |
| Stage length | 30 seconds |
| Added traffic ceiling | 10 HTTP requests/second globally across the generator |
| Think time | 1 second after each four-request cycle |
| Timed requests | At most approximately 900, plus 6 preflight requests |
| Success thresholds | Each endpoint has at least 5 samples, p95 <= 1,500 ms, error rate <= 1% |
| Error classification | 429, 4xx, 5xx, network failures, and timeouts count as failures |
| Automatic abort | Stop the current stage after 5 consecutive failures, or >1% failures after 20 requests; do not increase concurrency after a failed stage |
| Manual abort | Stop immediately for real-user errors, database connection pressure, billing/provider issues, or a production alert |
| Writes/cost | No speech upload or purchase verification is intentionally exercised. Existing GET handlers can seed usage/notifications, prune free history, and reconcile a stale Play subscription. Use disposable accounts with no purchase tokens. |

Preflight traffic is serialized and paced. The health check makes one database query. The runner does not create accounts or mint credentials. Place session tokens from your signed-in test accounts into `apps/api/private-tokens.json` on the load machine as a JSON array of strings. This file is ignored by Git. Do not paste session tokens into chat or shell commands.

From `apps/api`, after confirming the target URL and window:

```powershell
npm run perf:load -- --url=https://YOUR-CONFIRMED-PRODUCTION-ORIGIN --allow-remote --mode=dashboard --tokens-file=private-tokens.json --stages=1,2,5 --seconds=30 --think-ms=1000 --max-rps=10 --p95-ms=1500 --max-error-percent=1 --out=performance-results/production-dashboard.json
```

Run the test harness checks without contacting production:

```powershell
npm run test:load
```

Local health smoke tests can use `--mode=health --allow-unconfigured` only on localhost, with `DATABASE_URL` explicitly empty in the server process. This verifies the HTTP path and generator; it says nothing about database, authenticated traffic, or speech capacity.

After `npm run build`, `node scripts/local-health-smoke.mjs` starts a temporary localhost production server with the database explicitly disabled and a generated local session secret, checks malformed-JSON/cache-header behavior, runs the health smoke, and stops the server. Its report is `performance-results/local-health-smoke.json`.

## What the result means

The JSON report contains status counts, response bytes, timeouts, achieved throughput, per-endpoint p50/p95/p99, and load-generator event-loop p99. It contains no tokens, response bodies, emails, or transcript text. A slow or saturated generator invalidates a server-capacity conclusion.

This is a closed-loop test: users wait for responses and for think time. The global ceiling may become the limiting factor. `highestPassingVus` means the highest tested level meeting the thresholds for this exact workload. It is not a maximum supported user count. `capacityEstablished` stays false deliberately. A low-RPS run at 50 VUs is not evidence that the complete app supports 50 simultaneous speech sessions.

Once the first window passes, agree on another bounded window before raising concurrency or traffic. Measure 10/25/50/100+ VUs only while watching Vercel function latency/errors, CPU/memory, Neon CPU/active connections/lock waits, and real-user telemetry. Report sustainable throughput and p95/p99 at the failure boundary, then reserve headroom rather than operating at that boundary.

## Database and speech capacity

Dashboard traffic exercises real database reads and incidental GET writes. It does not exercise the transaction pool used for usage charging, Deepgram concurrency, Google sign-in capacity, Play verification capacity, or audio uploads.

The next phase requires a separately agreed job/cost budget and a user-supplied speech WAV fixture. Exercise authorize -> direct Deepgram upload -> complete under dedicated test accounts with sufficient quota. Measure each phase independently, validate the saved transcript and ledger, and confirm duplicate completion never charges twice. Do not invent completion metadata or use a health endpoint as a substitute for this flow.

For repeatable saturation and transaction-race testing, provision an isolated API/database branch with production-like row counts. Include same-account concurrent completions, quota exhaustion, month rollover, subscription changes, disabled history, duplicate completion, slow dependencies, and disconnects. These tests can mutate quotas/history and should not run against ordinary production accounts.

The transaction pool currently allows 5 connections per warm process, with a 5-second acquire timeout and a 15-second query timeout. HTTP queries use a separate transport. Neither `5` nor PostgreSQL `max_connections` is a user-capacity number; fleet size, query duration, locks, compute size, and external provider limits all matter.

## On-device smoothness

Use a physical Android device and a profile build. Capture Flutter frame timings during home scrolling, opening history, recording, stopping a long recording, cancellation during finalization, and background/resume. Repeat app and floating-bubble recording paths. Test rapid double Stop, Stop then Cancel, service destruction, pause/resume, and microphone interruption. Verify no stale result is delivered and cancelled temporary audio is removed.

At 60 Hz, the frame budget is about 16.7 ms; at 120 Hz, about 8.3 ms. Record frame build/raster p95/p99, dropped frames, memory, device model, refresh rate, Android version, build mode, network, and recording length. Widget tests and successful Kotlin compilation cannot establish these timings.
