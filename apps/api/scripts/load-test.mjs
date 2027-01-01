import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { performance, monitorEventLoopDelay } from 'node:perf_hooks';
import { setTimeout as delay } from 'node:timers/promises';

const paths = {
  health: ['/api/health'],
  dashboard: ['/api/usage', '/api/transcription/history?page=1&limit=30', '/api/preferences', '/api/notifications'],
};

function number(value, fallback, min, max, name) {
  const parsed = value === undefined ? fallback : Number(value);
  if (!Number.isInteger(parsed) || parsed < min || parsed > max) {
    throw new Error(`${name} must be an integer between ${min} and ${max}`);
  }
  return parsed;
}

export function parseOptions(args) {
  const values = {};
  const allowed = new Set(['url', 'mode', 'stages', 'seconds', 'think-ms', 'timeout-ms', 'p95-ms', 'max-error-percent', 'max-rps', 'tokens-file', 'out', 'allow-remote', 'allow-unconfigured', 'help']);
  for (const arg of args) {
    const match = /^--([a-z-]+)(?:=(.*))?$/.exec(arg);
    if (!match || !allowed.has(match[1])) throw new Error(`Unknown option: ${arg.split('=')[0]}`);
    values[match[1]] = match[2] ?? true;
  }
  if (values.help) return { help: true };
  const url = new URL(values.url ?? 'http://127.0.0.1:3000');
  if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password || url.search || url.hash || url.pathname !== '/') {
    throw new Error('url must be an HTTP(S) origin without credentials, query, or path');
  }
  const local = ['127.0.0.1', 'localhost', '[::1]'].includes(url.hostname);
  if (!local && values['allow-remote'] !== true) throw new Error('Remote targets require --allow-remote after agreeing on a test window');
  const mode = values.mode ?? 'dashboard';
  if (!paths[mode]) throw new Error('mode must be dashboard or health');
  if (values['allow-unconfigured'] && (!local || mode !== 'health')) {
    throw new Error('allow-unconfigured is limited to local health smoke tests');
  }
  const stages = String(values.stages ?? '1,5,10,25,50').split(',').map(v => number(v, 1, 1, 1000, 'stages'));
  if (stages.length > 10 || stages.some((v, i) => i > 0 && v <= stages[i - 1])) throw new Error('stages must contain at most 10 increasing concurrency levels');
  return {
    url: url.origin, mode, stages,
    seconds: number(values.seconds, 15, 1, 300, 'seconds'),
    thinkMs: number(values['think-ms'], 1000, 0, 60000, 'think-ms'),
    timeoutMs: number(values['timeout-ms'], 10000, 100, 60000, 'timeout-ms'),
    p95Ms: number(values['p95-ms'], 1500, 1, 60000, 'p95-ms'),
    maxErrorPercent: number(values['max-error-percent'], 1, 0, 100, 'max-error-percent'),
    maxRps: number(values['max-rps'], 20, 1, 1000, 'max-rps'),
    tokensFile: values['tokens-file'], out: values.out ?? 'performance-results/load-test.json',
    allowUnconfigured: values['allow-unconfigured'] === true,
  };
}

function stats() {
  return { count: 0, errors: 0, timeouts: 0, bytes: 0, sum: 0, statuses: {}, histogram: new Uint32Array(60002) };
}

function record(metric, status, ms, bytes, timeout) {
  metric.count++;
  if (status !== 200) metric.errors++;
  if (timeout) metric.timeouts++;
  metric.bytes += bytes;
  metric.sum += ms;
  metric.statuses[status] = (metric.statuses[status] ?? 0) + 1;
  metric.histogram[Math.min(60001, Math.ceil(ms))]++;
}

function summarize(metric) {
  function percentile(fraction) {
    const target = Math.ceil(metric.count * fraction);
    let n = 0;
    for (let i = 0; i < metric.histogram.length; i++) {
      n += metric.histogram[i];
      if (n >= target) return i;
    }
    return null;
  }
  return {
    requests: metric.count, errors: metric.errors, timeouts: metric.timeouts,
    errorPercent: metric.count ? metric.errors / metric.count * 100 : 100,
    bytes: metric.bytes, statuses: metric.statuses,
    meanMs: metric.count ? Math.round(metric.sum / metric.count) : null,
    p50Ms: metric.count ? percentile(.5) : null,
    p95Ms: metric.count ? percentile(.95) : null,
    p99Ms: metric.count ? percentile(.99) : null,
  };
}

async function request(config, path, token) {
  const response = await fetch(`${config.url}${path}`, {
    headers: token ? { Authorization: `Bearer ${token}` } : {},
    redirect: 'manual', signal: AbortSignal.timeout(config.timeoutMs),
  });
  const body = await response.arrayBuffer();
  return { status: response.status, body, bytes: body.byteLength };
}

export async function runLoadTest(config, onStage = () => {}) {
  const tokens = config.tokens ?? (config.tokensFile ? JSON.parse(await readFile(config.tokensFile, 'utf8')) : []);
  if (!Array.isArray(tokens) || tokens.some(t => typeof t !== 'string' || !t.trim())) throw new Error('tokens-file must contain a JSON array of nonempty session tokens');
  const health = await request(config, '/api/health');
  const state = JSON.parse(new TextDecoder().decode(health.body));
  if (health.status !== 200 || state.status !== 'ok' || (state.database !== 'connected' && !config.allowUnconfigured)) {
    throw new Error('Health preflight failed: a connected database is required');
  }
  if (config.mode === 'dashboard') {
    if (tokens.length < Math.max(...config.stages)) throw new Error('Provide one distinct test-account token per maximum virtual user');
    const users = new Set();
    // Serialize preflight to avoid a traffic burst before the bounded stages.
    for (const token of tokens.slice(0, Math.max(...config.stages))) {
      const response = await request(config, '/api/user', token);
      if (response.status !== 200) throw new Error('Test-account preflight failed; check session expiry and target environment');
      const id = JSON.parse(new TextDecoder().decode(response.body)).user?.id;
      if (!id || users.has(id)) throw new Error('Each virtual user requires a different test account');
      users.add(id);
      await delay(1000 / config.maxRps);
    }
  }
  const result = {
    startedAt: new Date().toISOString(), target: config.url, mode: config.mode,
    database: state.database, secondsPerStage: config.seconds, thinkMs: config.thinkMs,
    maxRps: config.maxRps, thresholds: { p95Ms: config.p95Ms, maxErrorPercent: config.maxErrorPercent },
    measurement: 'Closed-loop virtual users, paced by a global request ceiling; latency includes response body, excludes pacing.',
    capacityEstablished: false, highestPassingVus: 0, stages: [],
  };
  let nextRequestAt = 0;
  for (const vus of config.stages) {
    const loop = monitorEventLoopDelay({ resolution: 20 });
    loop.enable();
    const total = stats();
    const endpoints = Object.fromEntries(paths[config.mode].map(path => [path, stats()]));
    const started = performance.now();
    nextRequestAt = started;
    const ends = started + config.seconds * 1000;
    let consecutiveErrors = 0;
    let stoppedEarly = false;
    await Promise.all(Array.from({ length: vus }, async (_, vu) => {
      while (!stoppedEarly && performance.now() < ends) {
        for (const path of paths[config.mode]) {
          const slot = Math.max(performance.now(), nextRequestAt);
          if (slot >= ends || stoppedEarly) return;
          nextRequestAt = slot + 1000 / config.maxRps;
          await delay(Math.max(0, slot - performance.now()));
          if (stoppedEarly) return;
          const begin = performance.now();
          let status = 0, bytes = 0, timeout = false;
          try {
            const response = await request(config, path, tokens[vu]);
            status = response.status;
            bytes = response.bytes;
          } catch (error) {
            timeout = error?.name === 'TimeoutError' || error?.name === 'AbortError';
          }
          const ms = performance.now() - begin;
          record(total, status, ms, bytes, timeout);
          record(endpoints[path], status, ms, bytes, timeout);
          consecutiveErrors = status === 200 ? 0 : consecutiveErrors + 1;
          if (consecutiveErrors >= 5 || (total.count >= 20 && total.errors / total.count * 100 > config.maxErrorPercent)) {
            stoppedEarly = true;
          }
        }
        if (config.thinkMs) await delay(Math.min(config.thinkMs, Math.max(0, ends - performance.now())));
      }
    }));
    loop.disable();
    const elapsedSeconds = (performance.now() - started) / 1000;
    const summary = summarize(total);
    const perEndpoint = Object.fromEntries(Object.entries(endpoints).map(([path, metric]) => [path, summarize(metric)]));
    const passed = Object.values(perEndpoint).every(m => m.requests >= 5 && m.errorPercent <= config.maxErrorPercent && m.p95Ms <= config.p95Ms);
    const stage = {
      vus, elapsedSeconds: +elapsedSeconds.toFixed(2), requestsPerSecond: +(summary.requests / elapsedSeconds).toFixed(2),
      ...summary, passed: passed && !stoppedEarly, stoppedEarly, endpoints: perEndpoint, generatorEventLoopP99Ms: +(loop.percentile(99) / 1e6).toFixed(2),
    };
    result.stages.push(stage);
    onStage(stage);
    if (!stage.passed) break; // Stop ramping when latency, availability, or sample count fails.
    result.highestPassingVus = vus;
  }
  result.finishedAt = new Date().toISOString();
  result.note = config.mode === 'health'
    ? 'Health smoke only. This does not establish authenticated app, database transaction, or speech capacity.'
    : 'Passing VUs apply only to this request mix, pacing, data, and environment. Maximum capacity and speech concurrency remain unmeasured.';
  return result;
}

async function main() {
  const config = parseOptions(process.argv.slice(2));
  if (config.help) {
    console.log('node scripts/load-test.mjs --url=http://127.0.0.1:3000 --mode=dashboard --tokens-file=private-tokens.json --stages=1,5,10 --seconds=30 --max-rps=10 --out=performance-results/run.json\nRemote targets require --allow-remote. Health smoke: --mode=health. No account tokens or response contents are saved.');
    return;
  }
  const result = await runLoadTest(config, stage => console.log(JSON.stringify({ vus: stage.vus, rps: stage.requestsPerSecond, p95Ms: stage.p95Ms, errors: stage.errors, passed: stage.passed })));
  await mkdir(dirname(resolve(config.out)), { recursive: true });
  await writeFile(config.out, JSON.stringify(result, null, 2) + '\n');
  console.log(`Report: ${config.out}. ${result.note}`);
  if (result.stages.some(stage => !stage.passed)) process.exitCode = 1;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch(() => {
    // Do not print fetch/JSON errors that might include account credentials.
    console.error('Load test stopped. Verify arguments, health, unique account tokens, and connectivity. Run --help for usage.');
    process.exitCode = 1;
  });
}
