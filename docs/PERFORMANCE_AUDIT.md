# Performance and reliability review

January 1, 2027. Changes are in the workspace and have not been deployed. Pre-existing onboarding, artwork, overlay, and build edits were preserved.

## Implemented changes

| Path | Previous work | Current behavior and evidence |
| --- | --- | --- |
| Android recording Stop/Cancel | Main thread slept 90 ms on Stop, joined the audio writer for up to 800 ms, then processed WAV data | Runs shutdown/DSP/file work and cancellation/error cleanup on a worker. Main-thread phase updates remain immediate. Finalization guards duplicate Stop/Start/Pause/Resume and rejects stale callbacks after Cancel/destruction. Native compilation passes; physical-device lifecycle/frame testing remains required. |
| Home recording subscription | Entire dashboard watched every amplitude/duration state update | Watches phase only; recording waveform consumers remain independent. |
| Encrypted session reads | A platform/decryption call for each API request | Shares the initial read and caches the session in memory; save/clear update the cache. Tests cover 100 simultaneous reads, storage errors, and stale-read-after-sign-out. |
| Mobile GET requests | Identical simultaneous requests sent separately | Shares matching in-flight reads per account/query. No persistent response cache. A completed mutation invalidates pending-read reuse. Tests cover account separation, freshness, and 100 matching requests. |
| Sign-in preparation | Preferences and permission refreshes awaited sequentially | Independent preparation runs concurrently. |
| Notification refresh triggers | Any permission-controller state change recreated the controller and fetched alerts | Watches relevant account identity/status and dictation readiness only. |
| Weekly activity | Fetched every ledger entry for the week | SQL aggregates to at most 7 UTC daily rows. Negative entries retain the existing nonnegative chart behavior. A read-only synthetic database fixture verified timestamp mapping and aggregation. |
| Free-history pruning | Read all transcript IDs and sent an ID list back to Postgres to delete | One SQL statement deletes older rows and returns a scalar count. User scoping and deterministic timestamp/ID order are preserved. |
| Subscription reconciliation | Simultaneous endpoints repeated the same user's reconciliation | Shares only in-flight work per user/process, clears failures/completions, and does not cache entitlement/quota decisions. A 100-call regression test observes one query. |
| Product seeding | Process-global success flag could outlive transaction rollback | Per-client promise cache coalesces concurrent seeds and retries failures; a seed inside a transaction cannot mark another client as seeded. |
| API reads | Usage/catalog, history/count, and user/preferences had independent sequential reads | These independent reads now run concurrently. Notifications no longer fetch weekly chart data. |
| Play authentication | Recreated GoogleAuth for each verification | Reuses the auth client and its token caching while credentials remain the same. |
| Transaction connections | Default pool settings and a newly wrapped Drizzle client on each lookup | Reuses the Drizzle client, caps each process at 5 connections, bounds acquire/query waits, handles idle connection errors, and explicitly supplies the Node WebSocket implementation. |
| Rate limiter | Expired keys stayed in an unbounded map | Expired windows are swept; memory is capped at 10,000 buckets. Active limits are retained and overflow fails closed. This remains a fixed-window, per-instance limiter. |
| Error/response handling | Malformed JSON could become a 500 or be swallowed | Malformed JSON returns 400. API responses carry private/no-store cache headers. |
| Analyzer cleanup | Unused declarations/imports/assertions and missing braces | Removed actionable application warnings and applied brace fixes. SDK Material import deprecation notices remain. |
| Dependencies | Audit identified 11 findings including high/critical resource-exhaustion and test-tool findings | Updated ws, Zod, Google auth, and Vitest, refreshed compatible locked dependencies including Next.js 16.5.3, and scoped an esbuild override for the legacy migration helper. Clean `npm ci` succeeds; final audit reports 0 vulnerabilities. |

These changes reduce identified work and fix concrete blocking/error paths. No before/after production latency percentage or maximum concurrency is claimed.

## Database evidence

Read-only Neon CLI checks completed for table sizes, index sizes, and sequential scans, using the existing configured connection. No database migration, extension installation, account mutation, or stress workload was performed.

The largest observed application table was `transcription_jobs` at 264 KB; usage ledger was 64 KB and transcripts 48 KB. Existing indexes include user/time indexes for history, jobs, ledger, notifications, plus the usage-period uniqueness and subscription lookup indexes. Sequential scans on tables this small do not by themselves justify another index. Slow-query/outlier diagnostics were unavailable, so no unsupported index tuning or compute-capacity claim is made.

Machine-specific diagnostics are ignored by Git:

- `apps/api/performance-results/database-inspection.json`
- `apps/api/performance-results/npm-audit-after.json`
- `apps/api/performance-results/local-health-smoke.json`

## Verification

The API suite has 51 passing tests; one live speech test is intentionally skipped. A route regression test verifies history count starts before the page query finishes. The load-runner suite has 3 passing checks using a local fixture server. API typechecking, the Next.js production build, clean dependency installation, and Drizzle migration consistency checks pass. Flutter has 88 passing tests, including 6 new network/session cases. Flutter analysis reports 0 errors, 0 warnings, and 35 SDK Material deprecation informational notices. Android native tests have 32 passing cases across 3 suites, and debug Kotlin compilation succeeds.

An actual local production-mode Next server also passed a database-disabled HTTP smoke at 1/10/50 virtual users, capped at 100 requests/second for 2 seconds per stage. The final run recorded 536 successful health requests, no errors, and p95 of 6 ms. This checks only localhost health handling and the load runner. It establishes no authenticated, database, or speech capacity and is not a before/after speed comparison. The same run verified an authenticated malformed JSON request returns 400 and private/no-store headers without touching a database.

Useful commands from `apps/api`:

```powershell
npm run typecheck
npm test
npm run test:load
npm run build
npx drizzle-kit check
npx tsx scripts/check-performance-sql.ts
npm audit
```

The SQL verification command makes one synthetic SELECT against the configured database; it does not read account data. The Neon diagnostic helper accepts the absolute path to an already installed `neon/dist/cli.js` and only runs predefined read-only checks:

```powershell
node scripts/inspect-db.mjs C:/path/to/neon/dist/cli.js
```

From `apps/mobile`, run `flutter analyze`, `flutter test`, and Android `gradlew :app:testDebugUnitTest :app:compileDebugKotlin`.

## Remaining evidence and limits

Production saturation testing is pending a coordinated window, confirmed target deployment, and dedicated test accounts. The exact first-run budget and stop conditions are in [LOAD_TESTING.md](LOAD_TESTING.md). App/API/database/speech capacity cannot be inferred from tests passing or current table sizes.

No physical Android device was connected. Frame timing, memory on long recordings, finalization/cancellation interactions, and actual speech round-trip latency require a profile-mode device run. The native service change has compilation/unit-test coverage, not an Android service lifecycle instrumentation test.

The installed Flutter prerelease SDK marks `package:flutter/material.dart` as deprecated. These informational notices are a framework migration issue; retaining the existing imports preserves compatibility with the app's earlier Flutter SDK support. Existing Android Gradle/Kotlin/Jetifier compatibility deprecation messages also remain. npm emits upstream Neon Auth / Better Fetch peer-version warnings during installation. Clean installation and builds pass, but these upstream compatibility notices have not been eliminated.

The rate limiter and reconciliation coalescing are process-local. A shared limiter is needed to enforce a global fleet quota. Pool size 5 is a conservative starting point, not a measured optimum. Paid-history offset pagination and exact counts can become expensive on large datasets; representative query plans and a versioned cursor-pagination/client update are needed before changing that API contract.

Re-run the dependency audit when deploying. The changes include major library upgrades and need normal Google sign-in, subscription restore, and validation smoke checks against the deployed API.

References checked during implementation: [Neon serverless driver](https://neon.com/docs/serverless/serverless-driver), [Drizzle selects/aggregation](https://orm.drizzle.team/docs/select), [ws advisory](https://github.com/advisories/GHSA-8862-65x6-997w), [Zod advisory](https://github.com/advisories/GHSA-mrhx-c7xc-m3w5), and [Zod migration guide](https://zod.dev/v4/changelog).
