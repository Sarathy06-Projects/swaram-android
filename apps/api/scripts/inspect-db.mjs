import nextEnv from '@next/env';
import { spawnSync } from 'node:child_process';
import { mkdir, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';

// Uses only predefined Neon read-only checks. Never print connection strings,
// statement text, account rows, or upstream error messages.
nextEnv.loadEnvConfig(process.cwd());
const cli = process.argv[2];
if (!cli || !process.env.DATABASE_URL) {
  console.error('Usage: node scripts/inspect-db.mjs /absolute/path/to/neon/dist/cli.js [report.json]');
  process.exit(1);
}
const report = { capturedAt: new Date().toISOString(), checks: {} };
for (const check of ['table-sizes', 'seq-scans', 'index-sizes', 'outliers']) {
  const result = spawnSync(process.execPath, [cli, 'inspect', 'db', check, '--db-url', process.env.DATABASE_URL, '-o', 'json'], {
    encoding: 'utf8', timeout: 20000, windowsHide: true, maxBuffer: 4 * 1024 * 1024,
  });
  if (result.status !== 0) {
    report.checks[check] = { available: false };
  } else {
    try {
      report.checks[check] = JSON.parse(result.stdout, (key, value) => /query|password|token|connection.*string|database.*url/i.test(key) ? undefined : value);
    } catch {
      report.checks[check] = { available: false };
    }
  }
  console.log(`${check}: ${result.status === 0 ? 'completed' : 'unavailable'}`);
}
const out = process.argv[3] ?? 'performance-results/database-inspection.json';
await mkdir(dirname(resolve(out)), { recursive: true });
await writeFile(out, JSON.stringify(report, null, 2) + '\n');
console.log(`Report saved: ${out}`);
