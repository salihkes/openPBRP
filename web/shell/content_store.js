// Keeps downloaded content on this device, each file under the SHA-256 the server names it by.
const STORE = 'content';
const SERVERS = '/api/servers';
const MANIFEST = '/assets/manifest.json';
// Every server of the site has its own path before this, and they share what has the same hash.
const BLOB = /\/(assets\/blobs\/([0-9a-f]{64})\.([a-z0-9]{1,8}))$/;
const LISTED = /[0-9a-f]{64}/g;
const PRUNED_KIND = 'pck';
const TIDY = 'tidy';

function hex(buffer) {
  return Array.from(new Uint8Array(buffer), (byte) => byte.toString(16).padStart(2, '0')).join('');
}

// Stores the reply only if its bytes have the hash it is named by.
async function keep(path, reply, sha) {
  const bytes = await reply.arrayBuffer();
  if (hex(await crypto.subtle.digest('SHA-256', bytes)) !== sha) {
    return;
  }
  const headers = {
    'Content-Type': reply.headers.get('Content-Type') || 'application/octet-stream',
    'Content-Length': String(bytes.byteLength),
  };
  const store = await caches.open(STORE);
  await store.put(path, new Response(bytes, { headers }));
}

// What is kept under this path; nothing when it is not here or the browser offers no store.
async function kept(path) {
  try {
    const store = await caches.open(STORE);
    return await store.match(path);
  } catch (reason) {
    return undefined;
  }
}

// The file from this device, or from the server and then kept. A request with a query asks for
// a fresh copy, past whatever is here.
async function supply(event, url, [, path, sha]) {
  const here = url.search === '' ? await kept(path) : undefined;
  if (here) {
    return here;
  }
  const reply = await fetch(event.request);
  if (reply.status === 200) {
    event.waitUntil(keep(path, reply.clone(), sha).catch(() => {}));
  }
  return reply;
}

async function textOf(path) {
  const reply = await fetch(path, { cache: 'no-cache' });
  if (reply.status !== 200) {
    throw new Error(path + ': ' + reply.status);
  }
  return reply.text();
}

// The hashes in the lists of all the site's servers.
async function listedHashes() {
  const { servers } = JSON.parse(await textOf(SERVERS));
  const lists = await Promise.all(servers.map((server) => textOf(server.path + MANIFEST)));
  return new Set(lists.join().match(LISTED) || []);
}

// Drops every kept pack that no server lists, so replaced content does not pile up.
async function tidy() {
  const listed = await listedHashes();
  if (listed.size === 0) {
    return;
  }
  const store = await caches.open(STORE);
  for (const request of await store.keys()) {
    const name = BLOB.exec(new URL(request.url).pathname);
    if (name && name[3] === PRUNED_KIND && !listed.has(name[2])) {
      await store.delete(request);
    }
  }
}

self.addEventListener('install', () => self.skipWaiting());

self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);
  const name = BLOB.exec(url.pathname);
  const whole = !event.request.headers.has('Range');
  if (name && whole && event.request.method === 'GET' && url.origin === self.location.origin) {
    event.respondWith(supply(event, url, name));
  }
});

self.addEventListener('message', (event) => {
  if (event.data === TIDY) {
    event.waitUntil(tidy().catch(() => {}));
  }
});
