import { spawn } from 'node:child_process';
import { createServer } from 'node:net';
import { once } from 'node:events';
import { randomBytes } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import { mkdir, writeFile } from 'node:fs/promises';
import { SignJWT } from 'jose';
import { parseOptions, runLoadTest } from './load-test.mjs';

// Isolated HTTP smoke only: explicitly disable the configured database and use
// a new local-only session secret. No account or provider credentials are used.
const reservation = createServer();
reservation.listen(0, '127.0.0.1');
await once(reservation, 'listening');
const port = reservation.address().port;
await new Promise(resolve => reservation.close(resolve));
const secret = randomBytes(32).toString('hex');
const server = spawn(process.execPath, ['node_modules/next/dist/bin/next', 'start', '-H', '127.0.0.1', '-p', String(port)], {
  env: { ...process.env, DATABASE_URL: '', APP_SESSION_SECRET: secret },
  stdio: 'ignore', windowsHide: true,
});
try {
  const url = `http://127.0.0.1:${port}`;
  let ready = false;
  for (let attempt = 0; attempt < 60; attempt++) {
    let response;
    try {
      response = await fetch(`${url}/api/health`, { signal: AbortSignal.timeout(1000) });
    } catch {
      if (server.exitCode !== null) throw new Error('Local server exited');
      await delay(250);
      continue;
    }
    const health = await response.json();
    if (health.database !== 'unconfigured') throw new Error('Database isolation failed');
    ready = true;
    break;
  }
  if (!ready) throw new Error('Local server did not start in time');
  const token = await new SignJWT({ email: 'local-smoke@example.test' })
    .setProtectedHeader({ alg: 'HS256' }).setSubject('00000000-0000-4000-8000-000000000001')
    .setIssuer('svaram-api').setAudience('svaram-mobile').setIssuedAt().setExpirationTime('1m')
    .sign(new TextEncoder().encode(secret));
  const invalid = await fetch(`${url}/api/preferences`, {
    method: 'PATCH', headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' }, body: '{',
    signal: AbortSignal.timeout(5000),
  });
  const cacheControl = invalid.headers.get('cache-control') ?? '';
  if (invalid.status !== 400 || !cacheControl.includes('no-store') || !cacheControl.includes('private')) {
    throw new Error('Malformed-JSON/cache-header HTTP smoke failed');
  }
  const config = parseOptions([`--url=${url}`, '--mode=health', '--allow-unconfigured', '--stages=1,10,50', '--seconds=2', '--think-ms=0', '--max-rps=100']);
  const report = await runLoadTest(config, stage => console.log(JSON.stringify({ vus: stage.vus, requests: stage.requests, p95Ms: stage.p95Ms, errors: stage.errors, passed: stage.passed })));
  report.httpChecks = { malformedJsonStatus: invalid.status, privateCacheHeaders: true };
  await mkdir('performance-results', { recursive: true });
  await writeFile('performance-results/local-health-smoke.json', JSON.stringify(report, null, 2) + '\n');
  if (report.stages.some(stage => !stage.passed)) process.exitCode = 1;
  console.log('Local database-free smoke complete. App/database/speech capacity remains unmeasured.');
} finally {
  server.kill();
  if (server.exitCode === null) await once(server, 'exit');
}
