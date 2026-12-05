const cacheName = 'sst-score-entry-shell-v1'
const route = '/school/score-entry'
const asset = url => url.origin === self.location.origin &&
  (url.pathname.startsWith('/_nuxt/') || ['/logo-sidebar.png', '/auth-recovery.js'].includes(url.pathname))

self.addEventListener('install', event => event.waitUntil(self.skipWaiting()))
self.addEventListener('activate', event => event.waitUntil((async () => {
  for (const name of await caches.keys()) {
    if (name.startsWith('sst-score-entry-shell-') && name !== cacheName) await caches.delete(name)
  }
  await self.clients.claim()
})()))

self.addEventListener('message', event => {
  if (event.data?.type !== 'prepare-score-entry' || !event.ports[0]) return
  const port = event.ports[0]
  event.waitUntil((async () => {
    try {
      const cache = await caches.open(cacheName)
      const response = await fetch(route, { credentials: 'omit', cache: 'reload' })
      if (!response.ok || response.redirected || !response.headers.get('content-type')?.includes('text/html')) {
        throw new Error('Score Entry could not be downloaded.')
      }
      const html = await response.clone().text()
      const files = new Set([
        ...event.data.assets.map(value => new URL(value, self.location.origin)).filter(asset).map(url => url.href),
        ...Array.from(html.matchAll(/(?:src|href)="([^"]+)"/g), match => new URL(match[1], self.location.origin))
          .filter(asset).map(url => url.href),
      ])
      if (!files.size) throw new Error('Score Entry assets could not be found.')
      await cache.addAll([...files].map(url => new Request(url, { credentials: 'omit', cache: 'reload' })))
      await cache.put(route, response)
      port.postMessage({ ready: true })
    } catch {
      port.postMessage({ ready: false })
    }
  })())
})

self.addEventListener('fetch', event => {
  const request = event.request
  const url = new URL(request.url)
  if (request.method !== 'GET' || url.origin !== self.location.origin) return
  if (request.mode === 'navigate' && url.pathname.replace(/\/$/, '') === route) {
    event.respondWith(fetch(request).catch(async () => (await caches.open(cacheName)).match(route)
      .then(response => response || new Response('Open Score Entry while online first.', { status: 503 }))))
  } else if (asset(url)) {
    event.respondWith((async () => {
      const cache = await caches.open(cacheName)
      const cached = await cache.match(request)
      if (cached) return cached
      const response = await fetch(request)
      if (response.ok && url.pathname.startsWith('/_nuxt/')) await cache.put(request, response.clone())
      return response
    })())
  }
})
