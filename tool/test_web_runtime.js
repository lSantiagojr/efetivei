const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const {test} = require('node:test');

const scope = 'https://example.com/app/';
const manifest = [
  {path: 'index.html', types: ['text/html'], optional: false},
  {path: 'main.dart.js', types: ['text/javascript'], optional: false},
  {path: 'catalog.json', types: ['application/json'], optional: true},
];

function worker(responses) {
  const listeners = {};
  const entries = new Map();
  const cache = {
    put: async (url, response) => entries.set(url, response),
    match: async url => entries.get(typeof url === 'string' ? url : url.url),
  };
  const source = fs.readFileSync('web/sw.js', 'utf8')
    .replace('/* WEB_ASSETS_START */ [] /* WEB_ASSETS_END */', JSON.stringify(manifest))
    .replace('/* WEB_VERSION_START */ null /* WEB_VERSION_END */', '"test"');
  vm.runInNewContext(source, {
    URL, Request, Response,
    self: {
      registration: {scope},
      addEventListener: (type, listener) => listeners[type] = listener,
    },
    caches: {
      open: async () => cache,
      keys: async () => [],
      delete: async () => entries.clear(),
    },
    fetch: async request => responses.get(request.url).clone(),
  });
  return {
    entries,
    install: () => {
      let result;
      listeners.install({waitUntil: promise => result = promise});
      return result;
    },
    navigate: url => {
      let result;
      listeners.fetch({
        request: {url, method: 'GET', mode: 'navigate', headers: new Headers()},
        respondWith: promise => result = promise,
      });
      return result;
    },
  };
}

test('optional invalid response does not prevent core installation', async () => {
  const index = new Response('<html>', {headers: {'content-type': 'text/html'}});
  const redirect = index.clone.bind(index);
  index.clone = () => {
    const response = redirect();
    Object.defineProperty(response, 'redirected', {value: true});
    return response;
  };
  const sw = worker(new Map([
    [scope + 'index.html', index],
    [scope + 'main.dart.js', new Response('js', {headers: {'content-type': 'text/javascript'}})],
    [scope + 'catalog.json', new Response('<html>', {headers: {'content-type': 'text/html'}})],
  ]));
  await sw.install();
  assert.equal(sw.entries.size, 2);
  assert.equal(sw.entries.get(scope + 'index.html').redirected, false);
  assert.equal(await sw.entries.get(scope + 'index.html').text(), '<html>');
});

test('invalid core response aborts installation and clears incomplete cache', async () => {
  const sw = worker(new Map([
    [scope + 'index.html', new Response('<html>', {headers: {'content-type': 'text/html'}})],
    [scope + 'main.dart.js', new Response('<html>', {headers: {'content-type': 'text/html'}})],
  ]));
  await assert.rejects(sw.install(), /Incomplete core assets/);
  assert.equal(sw.entries.size, 0);
});

test('an old controlled tab uses its own shell while the new build waits', async () => {
  const html = version => new Response('const appVersion = "' + version + '";', {
    headers: {'content-type': 'text/html'},
  });
  const responses = new Map([
    [scope + 'index.html', html('old')],
    [scope + 'main.dart.js', new Response('js', {headers: {'content-type': 'text/javascript'}})],
    [scope + 'catalog.json', new Response('[]', {headers: {'content-type': 'application/json'}})],
  ]);
  const sw = worker(responses);
  await sw.install();
  responses.set(scope, html('new'));
  assert.equal(await (await sw.navigate(scope)).text(), 'const appVersion = "old";');
});

test('GIS download is deferred and a failed download can be retried', async () => {
  const inserts = [];
  const head = {appendChild: node => inserts.push(node)};
  let pluginNotifications = 0;
  const window = {onGoogleLibraryLoad: () => pluginNotifications++};
  const source = fs.readFileSync('web/gis_loader.js', 'utf8');
  vm.runInNewContext(source, {
    document: {head}, window, setTimeout, clearTimeout,
  });
  const script = () => ({
    tagName: 'SCRIPT',
    src: 'https://accounts.google.com/gsi/client',
    cloneNode: script,
    events: {},
    addEventListener(type, handler) { this.events[type] = handler; },
    remove() {},
  });
  head.appendChild(script());
  assert.equal(inserts.length, 0);
  const first = window.loadEfetiveiGoogle();
  assert.equal(inserts.length, 1);
  inserts[0].events.error();
  await assert.rejects(first, /GIS load failed/);
  const second = window.loadEfetiveiGoogle();
  assert.equal(inserts.length, 2);
  window.onGoogleLibraryLoad();
  await second;
  await window.loadEfetiveiGoogle();
  assert.equal(inserts.length, 2);
  window.onGoogleLibraryLoad();
  assert.equal(pluginNotifications, 1);
});
