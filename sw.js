// Offline shell: serve from cache at once, refresh in the background.
// The github.io origin is shared, so only touch caches named "streamtype-*".
const CACHE = 'streamtype-v1';
const PAGE = './';
const SHELL = [
  PAGE,
  './manifest.webmanifest',
  './icons/icon-192.png',
  './icons/icon-512.png',
  './icons/icon-maskable-512.png',
  './icons/apple-touch-icon.png',
];

self.addEventListener('install', event => {
  event.waitUntil(
    caches.open(CACHE)
      .then(cache => cache.addAll(SHELL.map(url => new Request(url, { cache: 'reload' }))))
      .then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', event => {
  event.waitUntil(
    caches.keys()
      .then(keys => Promise.all(keys
        .filter(key => key.startsWith('streamtype-') && key !== CACHE)
        .map(key => caches.delete(key))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', event => {
  const request = event.request;
  const scope = self.registration.scope;
  if (request.method !== 'GET' || !request.url.startsWith(scope)) return;

  // Every navigation is the one page, whatever its query string.
  const key = request.mode === 'navigate' ? new URL(PAGE, scope).href : request;

  const opened = caches.open(CACHE);
  const cached = opened.then(cache => cache.match(key)).catch(() => undefined);
  const fresh = fetch(key, { cache: 'no-cache' });
  const stored = fresh
    .then(response => {
      if (!response.ok) return;
      const copy = response.clone(); // clone before the body is read
      return opened.then(cache => cache.put(key, copy));
    })
    .catch(() => {}); // offline, or the cache is unavailable

  event.waitUntil(stored);
  event.respondWith(cached.then(hit => hit ||
    fresh.then(response => response.clone()).catch(() => Response.error())));
});
