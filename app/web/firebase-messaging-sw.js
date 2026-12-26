/* TrazAi Web Push Service Worker (Firebase Cloud Messaging) */
self.addEventListener('push', function (event) {
  let payload = {};
  try {
    payload = event.data ? event.data.json() : {};
  } catch (_) {
    payload = { notification: { title: 'TrazAi', body: event.data ? event.data.text() : '' } };
  }
  const notif = payload.notification || {};
  const title = notif.title || 'TrazAi • Atualização de pedido';
  const options = {
    body: notif.body || 'Você tem uma nova atualização no TrazAi.',
    icon: '/trazai-favicon.png',
    badge: '/trazai-favicon.png',
    data: payload.data || {},
    tag: (payload.data && payload.data.orderId) || 'trazai-push',
  };
  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (clients) {
      for (const client of clients) {
        if ('focus' in client) return client.focus();
      }
      if (self.clients.openWindow) return self.clients.openWindow('/');
    })
  );
});
