const scope = new URL(self.registration.scope);
const prefix = 'efetivei:' + scope.pathname + ':';
const version = /* WEB_VERSION_START */ null /* WEB_VERSION_END */;
const cacheName = prefix + version;
const manifest = /* WEB_ASSETS_START */ [] /* WEB_ASSETS_END */;
const assets = new Map(manifest.map(asset => [new URL(asset.path, scope).href, asset]));
const shell = new URL('index.html', scope).href;

async function cacheAsset(cache, url, asset) {
  const response = await fetch(new Request(url, {cache: 'reload'}));
  const type = (response.headers.get('content-type') || '').split(';')[0].trim().toLowerCase();
  if (!response.ok || !asset.types.includes(type)) {
    throw new Error('Invalid asset response: ' + url);
  }
  // Uma resposta redirecionada não pode atender uma navegação offline.
  const stored = url === shell && response.redirected
    ? new Response(await response.blob(), {headers: response.headers, status: response.status})
    : response;
  await cache.put(url, stored);
}

self.addEventListener('install', event => {
  event.waitUntil((async () => {
    if (!version || !assets.has(shell)) throw new Error('Missing generated asset manifest');
    // Uma migração de URL do SW pode instalar novamente o mesmo conteúdo.
    if ((await caches.keys()).includes(cacheName)) {
      const existing = await caches.open(cacheName);
      const core = [...assets].filter(([, asset]) => !asset.optional);
      const complete = await Promise.all(core.map(([url]) => existing.match(url)));
      if (complete.every(Boolean)) return;
    }
    const cache = await caches.open(cacheName);
    try {
      const core = [...assets].filter(([, asset]) => !asset.optional);
      const results = await Promise.allSettled(core.map(([url, asset]) => cacheAsset(cache, url, asset)));
      if (results.some(result => result.status === 'rejected')) {
        throw new Error('Incomplete core assets');
      }
    } catch (error) {
      await caches.delete(cacheName);
      throw error;
    }
    await Promise.allSettled([...assets]
      .filter(([, asset]) => asset.optional)
      .map(([url, asset]) => cacheAsset(cache, url, asset)));
  })());
});

self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    for (const name of await caches.keys()) {
      if (name.startsWith(prefix) && name !== cacheName) await caches.delete(name);
    }
  })());
});

self.addEventListener('fetch', event => {
  const request = event.request;
  const url = new URL(request.url);
  if (request.method !== 'GET' || url.origin !== scope.origin ||
      !url.pathname.startsWith(scope.pathname) ||
      request.headers.has('Authorization')) return;

  if (request.mode === 'navigate') {
    event.respondWith((async () => {
      const cache = await caches.open(cacheName);
      try {
        const response = await fetch(request);
        if (response.ok) {
          // A aba controlada deve carregar a casca do mesmo build dos assets.
          const cached = await cache.match(shell);
          if (cached && response.headers.get('content-type')?.includes('text/html')) {
            const build = html => html.match(/const appVersion\s*=\s*([^;]+);/)?.[1];
            const remote = build(await response.clone().text());
            const local = build(await cached.clone().text());
            if (remote && local && remote !== local) return cached;
          }
          return response;
        }
        if (response.status < 500) return response;
        return await cache.match(shell) || response;
      } catch (_) {
        return await cache.match(shell) || Response.error();
      }
    })());
    return;
  }

  if (!assets.has(url.href)) return;
  event.respondWith((async () => {
    const cache = await caches.open(cacheName);
    return await cache.match(request) || await fetch(request);
  })());
});
