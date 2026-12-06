import assert from 'node:assert/strict';
import { test } from 'node:test';
import { runDriverPhotoCleanup } from './cleanup.mjs';

const url = 'https://example.invalid';
const serviceKey = 'test-only';
const path = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb.jpg';
const rpcPath = '/rest/v1/rpc/claim_marketplace_driver_photo_cleanup_service';

function response(body, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: {'content-type':'application/json'} });
}
function fake(steps) {
  let i = 0;
  const fetchImpl = async (target, options) => {
    const step = steps[i++];
    assert.ok(step, 'unexpected request');
    assert.equal(new URL(target).pathname, step.path);
    assert.equal(options.method, step.method ?? 'POST');
    assert.equal(options.headers.Authorization, 'Bearer test-only');
    assert.deepEqual(JSON.parse(options.body), step.body);
    if (step.networkFailure) throw new Error('test connection loss');
    return response(step.result, step.status ?? 200);
  };
  return { fetchImpl, verify: () => assert.equal(i, steps.length) };
}
const claim = (paths, seeded = 0) => ({
  path: rpcPath, body: {reconcile_only:false},
  result: {paths, seeded, reconciled:0},
});
const reconcile = (count, verified = count ? [path] : []) => ({
  path: rpcPath, body: {reconcile_only:true},
  result: {paths:[], seeded:0, reconciled:count, reconciled_paths:verified},
});
const remove = (overrides = {}) => ({
  path:'/storage/v1/object/marketplace-media', method:'DELETE',
  body:{prefixes:[path]}, result:[], ...overrides,
});
test('empty queue never calls Storage', async () => {
  const f = fake([claim([])]);
  const result = await runDriverPhotoCleanup({url, serviceKey, fetchImpl:f.fetchImpl});
  assert.deepEqual(result, {ok:true, seeded:0, requested:0, reconciled:0});
  f.verify();
});
test('deletion uses only claimed path and reconciles verified absence', async () => {
  const f = fake([claim([path], 1), remove(), reconcile(1)]);
  const result = await runDriverPhotoCleanup({url, serviceKey, fetchImpl:f.fetchImpl});
  assert.deepEqual(result, {ok:true, seeded:1, requested:1, reconciled:1});
  f.verify();
});
test('HTTP deletion error still reconciles and reports retry needed', async () => {
  const f = fake([claim([path]), remove({status:403}), reconcile(0)]);
  const result = await runDriverPhotoCleanup({url, serviceKey, fetchImpl:f.fetchImpl});
  assert.equal(result.ok,false);
  assert.equal(result.reconciled,0);
  f.verify();
});
test('network loss still reconciles partial success', async () => {
  const f = fake([claim([path]), remove({networkFailure:true}), reconcile(1)]);
  const result = await runDriverPhotoCleanup({url, serviceKey, fetchImpl:f.fetchImpl});
  assert.equal(result.ok,false);
  assert.equal(result.reconciled,1);
  f.verify();
});
test('Storage success is not proof of physical deletion', async () => {
  const f = fake([claim([path]), remove(), reconcile(0)]);
  const result = await runDriverPhotoCleanup({url, serviceKey, fetchImpl:f.fetchImpl});
  assert.equal(result.ok,false);
  f.verify();
});
test('does not count an unrelated reconciliation as proof of deletion', async () => {
  const unrelated = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/cccccccc-cccc-4ccc-8ccc-cccccccccccc.jpg';
  const f = fake([claim([path]), remove(), reconcile(1, [unrelated])]);
  const result = await runDriverPhotoCleanup({url, serviceKey, fetchImpl:f.fetchImpl});
  assert.equal(result.ok,false);
  f.verify();
});
test('rejects invalid paths before invoking Storage', async () => {
  const f = fake([claim(['../../identity.jpg'])]);
  await assert.rejects(runDriverPhotoCleanup({url,serviceKey,fetchImpl:f.fetchImpl}), /CLEANUP_INVALID_RESPONSE/);
  f.verify();
});
test('rejects oversized batches', async () => {
  const f = fake([claim(Array(51).fill(path))]);
  await assert.rejects(runDriverPhotoCleanup({url,serviceKey,fetchImpl:f.fetchImpl}), /CLEANUP_INVALID_RESPONSE/);
  f.verify();
});
