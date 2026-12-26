importScripts('https://www.gstatic.com/firebasejs/12.17.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/12.17.0/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyAVDRuwMJZStQGCqHRGMuoNydCbG3JeUIo',
  authDomain: 'tuktuk-control-9e74c.firebaseapp.com',
  projectId: 'tuktuk-control-9e74c',
  storageBucket: 'tuktuk-control-9e74c.firebasestorage.app',
  messagingSenderId: '835856456604',
  appId: '1:835856456604:web:f9ce95c62e04f050fec659'
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  const title = payload.notification?.title || payload.data?.title;
  const body = payload.notification?.body || payload.data?.body;

  if (!title && !body) return;

  const data = payload.data || {};
  if (data.kind === 'marketplace_scheduled_open_offer') {
    const id = data.open_scheduled_offer_id;
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(id || '')) return;
    if (data.claim_deadline != null) {
      const deadline = Date.parse(data.claim_deadline);
      if (!Number.isFinite(deadline) || deadline <= Date.now()) return;
    }
    // Only a generic notice. The authenticated WebApp lists current offers.
    self.registration.showNotification('Reserva programada disponible', {
      body: 'Abre Reservas disponibles en Trabajos.',
      icon: 'icons/Icon-192.png',
      badge: 'icons/Icon-192.png',
      tag: 'tuktuk-open-scheduled-' + id.toLowerCase(),
      renotify: false,
      requireInteraction: false,
      data: {kind: 'marketplace_scheduled_open_offer', open_scheduled_offer_id: id}
    });
    return;
  }
  const isJob = data.kind === 'marketplace_job_available' &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(data.job_id || '');
  self.registration.showNotification(title || 'TukTuk Conductor', {
    body: body || '',
    icon: 'icons/Icon-192.png',
    badge: 'icons/Icon-192.png',
    tag: isJob ? 'tuktuk-job-' + data.job_id : undefined,
    renotify: isJob,
    requireInteraction: isJob,
    vibrate: isJob ? [250, 100, 250] : undefined,
    data: data
  });
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const data = event.notification.data || {};
  if (data.kind === 'marketplace_scheduled_open_offer') {
    const id = data.open_scheduled_offer_id;
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(id || '')) return;
    const target = new URL(self.registration.scope);
    target.searchParams.set('open_scheduled_offer_kind', data.kind);
    target.searchParams.set('open_scheduled_offer_id', id);
    event.waitUntil(clients.openWindow(target.toString()));
    return;
  }
  if (data.kind === 'marketplace_gps_recovery') {
    // Only open our own scope. Let the driver review the current shift.
    event.waitUntil(clients.matchAll({type: 'window', includeUncontrolled: true})
      .then(windows => {
        const current = windows.find(w => w.url.startsWith(self.registration.scope));
        return current ? current.focus() : clients.openWindow(self.registration.scope);
      }));
    return;
  }
  if (['marketplace_scheduled_assignment_offer', 'marketplace_scheduled_assignment_reminder'].includes(data.kind) &&
      /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(data.scheduled_assignment_id || '')) {
    const target = new URL(self.registration.scope);
    target.searchParams.set('scheduled_assignment_kind', data.kind);
    target.searchParams.set('scheduled_assignment_id', data.scheduled_assignment_id);
    event.waitUntil(clients.openWindow(target.toString()));
    return;
  }
  if (data.kind !== 'marketplace_job_available' ||
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(data.job_id || '')) return;
  const target = new URL(self.registration.scope);
  target.searchParams.set('marketplace_job_id', data.job_id);
  event.waitUntil(clients.openWindow(target.toString()));
});
