self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));
self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);
  if (url.pathname === '/through-the-worker') {
    event.respondWith(
        fetch(`http://ads.test${url.search.replace('?', ':')}/pages/link.html?worker`, {mode: 'no-cors'})
            .then(() => new Response('loaded'), () => new Response('blocked')));
  }
});
