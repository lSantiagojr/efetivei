const scope = new URL(self.registration.scope);
const prefix = 'efetivei:' + scope.pathname + ':';
const version = new URL(self.location.href).searchParams.get('v');
const cacheName = prefix + version;
const assets = new Set([
  "index.html",
  "flutter_bootstrap.js",
  "main.dart.js",
  "manifest.json",
  "favicon.png",
  "sqlite3.wasm",
  "drift_worker.js",
  "canvaskit/canvaskit.js",
  "canvaskit/canvaskit.wasm",
  "canvaskit/chromium/canvaskit.js",
  "canvaskit/chromium/canvaskit.wasm",
  "canvaskit/webparagraph/canvaskit.js",
  "canvaskit/webparagraph/canvaskit.wasm",
  "icons/Icon-192.png",
  "icons/Icon-512.png",
  "icons/Icon-maskable-192.png",
  "icons/Icon-maskable-512.png",
  "assets/AssetManifest.bin",
  "assets/AssetManifest.bin.json",
  "assets/FontManifest.json",
  "assets/NOTICES",
  "assets/assets/avatar.svg",
  "assets/assets/catalogo/autorais.json",
  "assets/assets/catalogo/boa_viagem.json",
  "assets/assets/catalogo/catalogo.json",
  "assets/assets/catalogo/estudo.json",
  "assets/assets/catalogo/figuras/103771-50.png",
  "assets/assets/catalogo/figuras/103771-52.png",
  "assets/assets/catalogo/figuras/103771-53.png",
  "assets/assets/catalogo/figuras/127688-16.png",
  "assets/assets/catalogo/figuras/127688-34.png",
  "assets/assets/catalogo/piloto.json",
  "assets/assets/catalogo/provas.json",
  "assets/assets/fonts/AtkinsonHyperlegibleNext-400.ttf",
  "assets/assets/fonts/AtkinsonHyperlegibleNext-500.ttf",
  "assets/assets/fonts/AtkinsonHyperlegibleNext-600.ttf",
  "assets/assets/fonts/AtkinsonHyperlegibleNext-700.ttf",
  "assets/assets/fonts/AtkinsonHyperlegibleNext-OFL.txt",
  "assets/assets/fonts/BricolageGrotesque-600.ttf",
  "assets/assets/fonts/BricolageGrotesque-700.ttf",
  "assets/assets/fonts/BricolageGrotesque-OFL.txt",
  "assets/assets/ritmo.svg",
  "assets/fonts/MaterialIcons-Regular.otf",
  "assets/fonts/fallback/Roboto-Regular.ttf",
  "assets/packages/material_ui/shaders/ink_sparkle.frag",
  "assets/packages/pdfrx/assets/pdfium.wasm",
  "assets/packages/pdfrx/assets/pdfium_client.js",
  "assets/packages/pdfrx/assets/pdfium_worker.js",
  "assets/shaders/ink_sparkle.frag",
  "assets/shaders/stretch_effect.frag"
].map(path => new URL(path, scope).href));

self.addEventListener('install', event => {
  event.waitUntil((async () => {
    const cache = await caches.open(cacheName);
    await cache.addAll([...assets].map(url => new Request(url, {cache: 'reload'})));
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    for (const name of await caches.keys()) {
      if (name.startsWith(prefix) && name !== cacheName) await caches.delete(name);
    }
    await self.clients.claim();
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
      try {
        const response = await fetch(request);
        if (response.ok) return response;
        if (response.status < 500) return response;
        const cache = await caches.open(cacheName);
        return await cache.match(new URL('index.html', scope).href) || response;
      } catch (_) {
        const cache = await caches.open(cacheName);
        return await cache.match(new URL('index.html', scope).href);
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
