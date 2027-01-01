import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { once } from 'node:events';
import { parseOptions, runLoadTest } from './load-test.mjs';

test('requires an explicit remote target opt-in and validates bounds', () => {
  assert.throws(() => parseOptions(['--url=https://example.com']), /Remote/);
  assert.throws(() => parseOptions(['--stages=5,1']), /increasing/);
  assert.throws(() => parseOptions(['--seconds=301']), /seconds/);
  assert.throws(() => parseOptions(['--max-rps=0']), /max-rps/);
  assert.throws(() => parseOptions(['--unknown=yes']), /Unknown/);
  assert.throws(() => parseOptions(['--url=https://example.com', '--allow-remote', '--allow-unconfigured']), /local health/);
});

test('measures the entire response and stops ramping on server failures', async t => {
  let fail = false;
  const server = createServer((req, res) => {
    res.setHeader('Content-Type', 'application/json');
    res.statusCode = fail ? 503 : 200;
    res.end(JSON.stringify({ status: 'ok', database: 'connected' }));
  });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => { server.closeAllConnections(); server.close(); });
  const options = parseOptions([`--url=http://127.0.0.1:${server.address().port}`, '--mode=health', '--stages=1,2', '--seconds=1', '--think-ms=0', '--max-rps=20']);
  const report = await runLoadTest(options, stage => { if (stage.vus === 1) fail = true; });
  assert.equal(report.stages.length, 2);
  assert.equal(report.stages[0].passed, true);
  assert.equal(report.stages[1].passed, false);
  assert.equal(report.stages[1].stoppedEarly, true);
  assert.equal(report.stages[1].statuses['503'], 5);
  assert.equal(report.highestPassingVus, 1);
  assert.equal(report.capacityEstablished, false);
});

test('rejects unhealthy database and duplicate account identities before ramping', async t => {
  let connected = false;
  const server = createServer((req, res) => {
    res.setHeader('Content-Type', 'application/json');
    res.end(JSON.stringify(req.url === '/api/user' ? { user: { id: 'same-account' } } : { status: 'ok', database: connected ? 'connected' : 'unconfigured' }));
  });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => { server.closeAllConnections(); server.close(); });
  const options = parseOptions([`--url=http://127.0.0.1:${server.address().port}`, '--stages=1,2']);
  await assert.rejects(() => runLoadTest(options), /connected database/);
  connected = true;
  await assert.rejects(() => runLoadTest({ ...options, tokens: ['token-a', 'token-b'] }), /different test account/);
});
