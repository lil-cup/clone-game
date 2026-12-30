// Проверяем экспорт в изолированных контекстах без доступа к сохранениям игрока.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const crypto = require('node:crypto');
const read = name => fs.readFileSync(__dirname + '/../../clone-game-web/' + name);
const html = read('index.html').toString();
const worker = read('index.service.worker.js').toString();
const client = html.slice(html.indexOf('// Проверяем сборку'), html.indexOf('const installedDisplay'));
const id = worker.match(/BUILD_ID = "([a-f0-9]+)"/)[1];
const next = 'a'.repeat(24);
const tick = () => new Promise(resolve => setImmediate(resolve));

async function testClient() {
	const events = {};
	const listen = (name, fn) => events[name] = fn;
	let reloads = 0, latest = id, registrations = 0;
	const document = {hidden:false, addEventListener:listen};
	const window = {addEventListener:listen, location:{reload:()=>reloads++}};
	const sw = {getRegistration:async()=>undefined,addEventListener:listen, controller:null, register:async url=>{
		assert(url.endsWith('?v='+latest));
		registrations++;
	}};
	function activate(build) {
		sw.controller = {postMessage:()=>events.message({source:sw.controller,data:{build}})};
	}
	function boot(build) {
		vm.runInNewContext(client, {window, document, navigator:{serviceWorker:sw},
			GODOT_CONFIG:{serviceWorker:'index.service.worker.js'}, PAGE_BUILD:build,
			fetch:async()=>({ok:true,json:async()=>({build:latest})}),
			setInterval:fn=>events.timer=fn, setTimeout, clearTimeout, AbortController, console});
	}
	boot(id);
	assert.equal(typeof window.gameUpdates.beforeStart, 'function');
	await tick();
	assert.equal(registrations,1);
	activate(id);
	events.controllerchange();
	window.gameUpdates.setMenu(true);
	await tick();
	assert.equal(reloads,0);
	boot(id);
	window.gameUpdates.setMenu(true);
	await tick();
	assert.equal(registrations,1);
	await events.timer();
	assert.equal(registrations,1);
	latest=next;
	await events.online();
	assert.equal(registrations,2);
	assert.equal(reloads,0);
	window.gameUpdates.setMenu(false);
	activate(next);
	events.controllerchange();
	assert.equal(reloads,0);
	window.gameUpdates.setMenu(true);
	assert.equal(reloads,1);
	boot(next);
	window.gameUpdates.setMenu(true);
	await tick();
	assert.equal(reloads,1);
	document.hidden=true;
	activate(id);
	events.controllerchange();
	assert.equal(reloads,1);
	document.hidden=false;
	events.visibilitychange();
	await tick();
	assert.equal(reloads,1); // старый контроллер не должен откатывать страницу
	latest=id;
	await events.focus();
	events.visibilitychange();
	await tick();
	assert.equal(reloads,2);
	boot(next);
	window.gameUpdates.setMenu(true);
	await tick();
	assert.equal(reloads,3);
	events.controllerchange();
	events.visibilitychange();
	await tick();
	assert.equal(reloads,3);
}

async function testStart() {
	const events = {};
	const listen = (name, fn) => events[name] = fn;
	const message = {}, bar = { removeAttribute() {} };
	const document = {hidden:false, addEventListener:listen,
		getElementById:name=>name==='update-message'?message:bar};
	let reloads=0;
	const window = {addEventListener:listen, location:{reload:()=>reloads++}};
	const worker = {state:'installing',addEventListener:listen,removeEventListener(){}};
	const sw = {addEventListener:listen,register:async()=>({installing:worker})};
	function boot(offline=false) {
		vm.runInNewContext(client,{window, document, navigator:{serviceWorker:sw},
			GODOT_CONFIG:{serviceWorker:'worker.js'},PAGE_BUILD:id,
			fetch:async()=>{if(offline) throw Error('offline');return {ok:true,json:async()=>({build:next})}},
			setInterval:()=>{},setTimeout,clearTimeout,AbortController,console:{warn(){}}});
		return window.gameUpdates.beforeStart();
	}
	const start=boot();
	await tick();
	events.message({data:{installing:next,done:7,total:15}});
	assert.equal(bar.value,7);
	assert.equal(message.hidden,false);
	assert.equal(reloads,0);
	sw.controller={postMessage:()=>events.message({source:sw.controller,data:{build:next}})};
	events.controllerchange();
	assert.equal(await start,false);
	assert.equal(reloads,1);
	sw.controller=null;
	const failed=boot();
	await tick();
	worker.state='redundant';
	events.statechange();
	assert.equal(await failed,true);
	assert.equal(await boot(true),true);
	assert.equal(reloads,1);
}

async function testCache() {
	const scope = 'https://example.org/game/';
	const stores = new Map(), downloads = [];
	let broken = false, active = 0, fetching = 0, peak = 0;
	const caches = {
		keys: async()=>Array.from(stores.keys()),
		delete: async name=>stores.delete(name),
		async open(name) {
			if (!stores.has(name)) stores.set(name,new Map());
			const data = stores.get(name);
			return {
				match:async url=>data.get(String(url))?.clone(),
				put:async (url,res)=>data.set(String(url),res)
			};
		}
	};
	function launch(script) {
		const events = {};
		const self = {registration:{scope},clients:{matchAll:async()=>[],claim:async()=>{}},
			addEventListener:(name,fn)=>events[name]=fn,skipWaiting:()=>active++};
		const fetch = async (url,options)=>{
			const name = new URL(url).pathname.split('/').pop();
			downloads.push(name);
			peak = Math.max(peak, ++fetching);
			await tick();
			fetching--;
			const bytes = read(name);
			assert.equal(options.integrity,'sha256-'+crypto.createHash('sha256').update(bytes).digest('base64'));
			if(broken && name==='index.html') throw Error('offline');
			return new Response(bytes);
		};
		vm.runInNewContext(script,{URL,Request,Response,self,caches,fetch,crypto:crypto.webcrypto,btoa,console});
		return (name,props={})=>new Promise((resolve,reject)=>{
			const done=p=>p.then(resolve,reject);
			events[name]({waitUntil:done,respondWith:done,...props});
		});
	}
	if(process.argv[2]) {
		const path = process.argv[2];
		const legacy = JSON.parse(fs.readFileSync(path+'/version.json')).build;
		const cache = await caches.open('Панда Болл-sw-cache-'+scope+'-'+legacy);
		const assets = JSON.parse(worker.match(/const ASSETS = (\{[^;]+\});/)[1]);
		const changed = [];
		for(const file of Object.keys(assets)){
			const data = fs.readFileSync(path+'/'+file);
			await cache.put(scope+file+'?v='+legacy,new Response(data));
			if(!data.equals(read(file))) changed.push(file);
		}
		const migration=launch(worker);
		await migration('install');
		assert.deepEqual([...downloads].sort(),changed.sort());
		console.log('PASS migration, downloaded',downloads);
		stores.clear();downloads.length=0;active=0;
	}
	// Обрыв при первой установке не оставляет частично заполненного кеша.
	const cold = launch(worker);
	broken = true;
	await assert.rejects(cold('install'));
	assert.equal(fetching, 0);
	assert.equal(stores.size, 0);
	assert.equal(active, 0);
	broken = false;
	downloads.length = 0;
	peak = 0;
	const old = launch(worker);
	await old('install');
	assert.equal(downloads.length,15);
	assert.equal(new Set(downloads).size,15);
	assert.equal(peak,3);
	await old('activate');
	const newWorker = launch(worker.replace(id,next));
	// Отсутствующий файл должен быть получен из сети.
	const previous = Array.from(stores.values())[0];
	previous.delete(scope+'index.html?v='+id);
	downloads.length=0;
	broken=true;
	await assert.rejects(newWorker('install'));
	assert.equal(active,1);
	assert.equal(stores.size,1);
	broken=false;
	downloads.length=0;
	await newWorker('install');
	assert.deepEqual(downloads,['index.html']);
	await newWorker('activate');
	assert.equal(stores.size,1);
	for(const file of ['','index.pck','index.wasm']){
		const response = await newWorker('fetch',{request:new Request(scope+file)});
		assert.deepEqual(Buffer.from(await response.arrayBuffer()),read(file||'index.html'));
	}
	assert.equal(JSON.parse(read('version.json')).build,id);
	assert(html.includes('const PAGE_BUILD = "'+id+'"'));
	assert(html.includes('await window.gameUpdates.beforeStart()'));
	assert(html.indexOf('await window.gameUpdates.beforeStart()') < html.indexOf('const engine = new Engine('));
}
testStart().then(testClient).then(testCache).then(()=>console.log('PASS PWA update scenarios and integrity'));
