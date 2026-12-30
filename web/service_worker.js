// Список файлов с контрольными суммами добавляет tools/export_web.py.
const prefix = 'Панда Болл-sw-cache-' + self.registration.scope + '-';
const cacheName = prefix + BUILD_ID;
const root = new URL(self.registration.scope);
const files = new Map(Object.entries(ASSETS).map(([name, hash]) => [
	new URL(name, root).href, hash,
]));

const manifestURL = new URL('.panda-assets', root).href;

async function previousBuild() {
	const name = (await caches.keys()).find(key => key.startsWith(prefix) && key !== cacheName);
	if (!name) return null;
	const cache = await caches.open(name);
	const manifest = await cache.match(manifestURL);
	return { cache, id: name.slice(prefix.length), hashes: manifest && await manifest.json() };
}

async function reuse(previous, url, hash) {
	if (!previous || (previous.hashes && previous.hashes[url] !== hash)) return null;
	const response = await previous.cache.match(url + '?v=' + previous.id);
	if (!response?.ok || previous.hashes) return response?.ok ? response : null;
	// Первая миграция со старой оболочки без сохранённого манифеста.
	const digest = await crypto.subtle.digest('SHA-256', await response.clone().arrayBuffer());
	return 'sha256-' + btoa(String.fromCharCode(...new Uint8Array(digest))) === hash ? response : null;
}

async function installBuild() {
	const previous = await previousBuild();
	const cache = await caches.open(cacheName);
	const clients = await self.clients.matchAll({includeUncontrolled:true, type:'window'});
	// Не ждём отдельного сетевого ответа для каждого из 15 файлов по очереди.
	// Если одна загрузка сорвалась, дожидаемся остальных записей до удаления кеша.
	const pending = files.entries();
	let done = 0, failure;
	async function download() {
		for (const [url, integrity] of pending) {
			if (failure) return;
			try {
				const target = url + '?v=' + BUILD_ID;
				const response = await reuse(previous, url, integrity) ||
					await fetch(target, {cache:'no-store', integrity});
				if (!response.ok) throw new Error('Недоступен ресурс ' + url);
				await cache.put(target, response);
				done++;
				for (const client of clients) {
					if (client.url.startsWith(root.href)) client.postMessage({installing:BUILD_ID, done, total:files.size});
				}
			} catch (error) {
				failure = error;
				return;
			}
		}
	}
	try {
		await Promise.all([download(), download(), download()]);
		if (failure) throw failure;
		await cache.put(manifestURL, new Response(JSON.stringify(Object.fromEntries(files))));
	} catch (error) {
		await caches.delete(cacheName);
		throw error;
	}
	await self.skipWaiting();
}

self.addEventListener('install', event => event.waitUntil(installBuild()));

self.addEventListener('activate', event => {
	event.waitUntil((async () => {
		await self.clients.claim();
		const names = await caches.keys();
		await Promise.all(names.filter(name => name !== cacheName &&
			(name.startsWith(prefix) || /^Панда Болл-sw-cache-\d+\|\d+$/.test(name)))
			.map(name => caches.delete(name)));
	})());
});

self.addEventListener('message', event => {
	if (event.data === 'version') event.source?.postMessage({build: BUILD_ID});
});

self.addEventListener('fetch', event => {
	if (event.request.method !== 'GET') return;
	const url = new URL(event.request.url);
	if (url.origin !== root.origin) return;
	if (url.pathname === root.pathname) url.pathname += 'index.html';
	url.search = '';
	if (!files.has(url.href)) return;
	url.search = '?v=' + BUILD_ID;
	event.respondWith((async () => {
		const cache = await caches.open(cacheName);
		return await cache.match(url.href) || fetch(event.request);
	})());
});
