const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');

const base = path.resolve(__dirname, '..');
const sw = readFileSync(path.join(base, 'web/firebase-messaging-sw.js'), 'utf8');
const html = readFileSync(path.join(base, 'web/index.html'), 'utf8');
const source = readFileSync(path.join(base, 'lib/presentation/marketplace_jobs.dart'), 'utf8');
const main = readFileSync(path.join(base, 'lib/main.dart'), 'utf8');
const service = readFileSync(path.join(base, 'lib/data/marketplace_service.dart'), 'utf8');
const notificationService = readFileSync(path.join(base, 'lib/services/push_notification_service.dart'), 'utf8');
const id = '10000000-0000-4000-8000-000000000001';

test('service worker no expone datos privados y usa etiqueta estable para reserva abierta', async () => {
  let onMessage = null;
  let click = null;
  const notes = [];
  const opened = [];
  const context = {
    importScripts() {},
    firebase: {
      initializeApp() {},
      messaging() { return {onBackgroundMessage(callback) { onMessage = callback; }}; },
    },
    self: {
      registration: {
        scope: 'https://fixture.test/tuktuk/app/',
        showNotification(title, options) { notes.push({title, options}); return Promise.resolve(); },
      },
      addEventListener(name, callback) { if (name === 'notificationclick') click = callback; },
    },
    clients: { openWindow(url) { opened.push(url); return Promise.resolve(); } },
    URL, Date, Number,
  };
  vm.runInNewContext(sw, context);
  assert.ok(onMessage && click);
  const payload = {data: {
    kind: 'marketplace_scheduled_open_offer', open_scheduled_offer_id: id,
    claim_deadline: '2099-01-01T12:00:00Z',
    title: 'CLIENTE PRIVADO', body: 'DIRECCION PRIVADA',
    phone: '55500000',
  }};
  onMessage(payload);
  onMessage(payload);
  assert.equal(notes.length, 1); // same worker suppresses duplicate delivery
  assert.equal(notes[0].options.tag, 'tuktuk-open-scheduled-' + id);
  assert.equal(notes[0].options.renotify, false);
  assert.equal(notes[0].options.requireInteraction, false);
  assert.equal(notes[0].title, 'Reserva programada disponible');
  assert.equal(notes[0].options.body, 'Abre Reservas disponibles en Trabajos.');
  assert.equal(JSON.stringify(notes[0].options.data),
    JSON.stringify({kind: 'marketplace_scheduled_open_offer', open_scheduled_offer_id: id}));
  onMessage({data: {...payload.data, open_scheduled_offer_id: 'bad'}});
  onMessage({data: {...payload.data, claim_deadline: '2000-01-01T12:00:00Z'}});
  assert.equal(notes.length, 1);
  click({notification: {close() {}, data: notes[0].options.data}, waitUntil(promise) {return promise;}});
  const url = new URL(opened[0]);
  assert.equal(url.pathname, '/tuktuk/app/');
  assert.equal(url.searchParams.get('open_scheduled_offer_kind'), 'marketplace_scheduled_open_offer');
  assert.equal(url.searchParams.get('open_scheduled_offer_id'), id);
  assert.equal(url.searchParams.has('marketplace_job_id'), false);
  assert.equal(url.searchParams.has('scheduled_assignment_id'), false);
});

test('entrada de Trabajo usa gate, readiness, marcador separado y no radar', () => {
  assert.match(notificationService, /bool\.fromEnvironment\('TUKTUK_OPEN_SCHEDULED_OFFERS_ENABLED', defaultValue: false\)\s*&&\s*\(kIsWeb \|\| bool\.fromEnvironment\('TUKTUK_OPEN_SCHEDULED_ANDROID_CAPABLE', defaultValue: false\)\)/);
  assert.match(service, /driver_marketplace_open_scheduled_android_ready/);
  assert.match(service, /driver_list_marketplace_open_scheduled_android_offers/);
  assert.match(service, /driver_claim_marketplace_open_scheduled_android_offer/);
  assert.match(main, /if \(marketplaceOpenScheduledOffersBuildEnabled\)/);
  assert.match(service, /driver_marketplace_open_scheduled_ready/);
  assert.match(service, /driver_list_marketplace_open_scheduled_offers/);
  assert.match(service, /driver_claim_marketplace_open_scheduled_offer/);
  assert.match(service, /driver_list_my_open_scheduled_reservations/);
  assert.match(source, /if \(_openScheduledOffersReady\) _openScheduledOffersTile\(\)/);
  assert.match(source, /MarketplaceOpenScheduledOffersScreen\(/);
  assert.match(source, /_active\.isEmpty && !_hasBlockingScheduledJobs/);
  assert.match(source, /_verifiedOpenScheduledClaimOwner == widget\.store\.user\?\.id/);
  assert.match(source, /_loadScope\('scheduled'\)/);
  assert.match(source, /_openWorkPanel\(1\)/);
  assert.match(html, /tag: 'tuktuk-open-scheduled-' \+ key, renotify: false/);
  assert.match(html, /recentOpenScheduledOffers/);
});
