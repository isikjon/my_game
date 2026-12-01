// Self-removing service worker. Copy it over build/web/flutter_service_worker.js
// before uploading (see server/DEPLOYMENT.md). Browsers that still have the old
// Flutter service worker fetch this file on their next visit, clear its cache
// and unregister it. New visitors never register a service worker at all.
self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.map((key) => caches.delete(key)));
    await self.registration.unregister();
  })());
});
