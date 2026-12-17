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

async function testCache() {
	const events = {}, scope='https://example.org/game/';
	let active=0, bad=false, store=new Map(), reply;
	const self={registration:{scope},addEventListener:(name,fn)=>events[name]=fn,skipWaiting:()=>active++};
	const cache={addAll:async requests=>{
		const batch=new Map();
		for(const request of requests){
			const url=new URL(request.url);
			const name=url.pathname.split('/').pop();
			const data=bad && name==='index.pck'?Buffer.from('bad'):read(name);
			assert.equal(request.integrity,'sha256-'+crypto.createHash('sha256').update(data).digest('base64'));
			batch.set(url.href,data);
		}
		store=batch;
	},match:async url=>store.get(url)};
	vm.runInNewContext(worker,{URL,Request,self,caches:{open:async()=>cache},fetch:()=>{throw Error('offline')}});
	const install=()=>events.install({waitUntil:p=>reply=p});
	install(); await reply;
	assert.equal(store.size,15);
	bad=true; install(); await assert.rejects(reply);
	assert.equal(active,1);
	for(const file of ['','index.pck','index.wasm']){
		events.fetch({request:new Request(scope+file),respondWith:p=>reply=p});
		assert((await reply).length);
	}
	assert.equal(JSON.parse(read('version.json')).build,id);
	assert(html.includes('const PAGE_BUILD = "'+id+'"'));
}
testClient().then(testCache).then(()=>console.log('PASS PWA update scenarios and integrity'));
