// Запускаем только код оболочки в изолированном контексте. Внешних запросов нет.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const read = file => fs.readFileSync(__dirname + '/../' + file, 'utf8');
const id = 116429582;
const tag = 'https://mc.yandex.ru/metrika/tag.js?id=' + id;
function extract(html) {
	const start = html.indexOf('const installedDisplay =');
	assert.ok(start !== -1 && html.indexOf('window.pandaMetrika =') > start, 'Нет определения режима или подключения Метрики');
	assert.ok(!html.includes('/watch/' + id), 'Нельзя обходить согласие через noscript');
	assert.match(html, /ym-hide-content/);
	assert.match(html, /ym-disable-keys/);
	return html.slice(start, html.indexOf('const root = document.documentElement', start));
}
const code = extract(read('web/shell.html'));
assert.equal(code, extract(read('web/shell_template.html')));
if (!process.argv.includes('--source')) assert.equal(code, extract(read('../clone-game-web/index.html')));

function visit({origin='https://pandaball.space', pwa=false, ios=false, standalone=ios, fullscreen=false,
	online=true, cookies='', blocked=false, fail=false, android=false, storage=new Map(), privateMode=false}={}) {
	const scripts = [], listeners = {};
	const document = {
		scripts, referrer: '', createElement(name) { assert.equal(name, 'script'); return {}; },
		head:{appendChild(s){ if (fail) throw Error('blocked'); scripts.push(s); }},
		set cookie(value){if (blocked) throw Error('cookies'); cookies = value;},
		get cookie(){if (blocked) throw Error('cookies'); return cookies;}
	};
	const navigator = {standalone,onLine:online, userAgent:ios ? 'iPhone' : android ? 'Android' : 'Macintosh'};
	const display = pwa ? 'standalone' : fullscreen ? 'fullscreen' : 'browser';
	const window = {
		matchMedia(query) {
			return {matches:query.split(',').some(mode => mode.trim() === '(display-mode: ' + display + ')')};
		},
		addEventListener(key,fn,opts){
			listeners[key] = (...args) => {if (opts?.once) delete listeners[key]; fn(...args);};
		},
		get localStorage(){
			if (privateMode) throw Error('storage');
			return {getItem:k=>storage.get(k),setItem:(k,v)=>storage.set(k,v)};
		}
	};
	const location = new URL(origin + '/');
	vm.runInNewContext(code, {window,document,location,navigator});
	assert.equal(scripts.length,0);
	assert.equal(window.ym,undefined);
	assert.equal(Object.keys(listeners).length,0);
	const accepted = () => window.pandaMetrika.start();
	return {accepted, scripts, listeners, window, navigator, cookies:()=>cookies};
}

const web = visit();
assert.equal(web.cookies(),'');
web.accepted();
web.accepted();
assert.equal(web.scripts.length,1);
assert.equal(web.scripts[0].src,tag);
assert.equal(web.scripts[0].async,true);
assert.equal(web.window.ym.a.length,2);
const [counter,method,options] = web.window.ym.a[0];
assert.equal(counter,id);
assert.equal(method,'init');
assert.equal(options.webvisor,true);
assert.equal(options.clickmap,true);
assert.equal(options.params['Режим запуска'],'Браузер');
assert.equal(options.params['Метка браузера'],undefined);
assert.match(web.cookies(),/^__Host-panda-web=1;.*Max-Age=2592000;.*Secure;.*SameSite=Lax/);
for (const [config,expected] of [
	[{ios:true,cookies:'other=x; __Host-panda-web=1'},'Есть'],
	[{pwa:true,cookies:'__Host-panda-web=10'},'Нет'],
	[{pwa:true,blocked:true},'Недоступна'],
	[{ios:true},'Нет']
]) {
	const p = visit(config);
	p.accepted();
	assert.equal(p.window.ym.a[0][2].params['Режим запуска'],'PWA');
	assert.equal(p.window.ym.a[0][2].params['Метка браузера'],expected);
	assert.equal(p.cookies(),config.cookies||'');
}
for (const origin of ['http://localhost:8000','https://pandaball.space.example','http://pandaball.space']) {
	const local = visit({origin});
	local.accepted();
	assert.equal(local.scripts.length,0);
	assert.equal(local.cookies(),'');
}
const offline = visit({online:false});
offline.accepted();
assert.equal(offline.scripts.length,0);
offline.navigator.onLine=true;
offline.listeners.online();
offline.accepted();
assert.equal(offline.scripts.length,1);
assert.equal(offline.window.ym.a.length,2);
const denied = visit({blocked:true});
denied.accepted();
assert.equal(denied.scripts.length,1);
assert.doesNotThrow(visit({fail:true}).accepted);

const actions = v => Array.from(v.window.ym?.a || [], a => JSON.parse(JSON.stringify([...a])));
const goals = v => actions(v).filter(a => a[1] === 'reachGoal').map(a => a[2]);
const play = v => {
	const m = v.window.pandaMetrika;
	m.levelComplete(15, 2, true);
	m.levelComplete(15, 1, false);
	for (const b of ['slot', 'pick', 'shuffle', 'speed']) m.boosterUsed(b, 27);
	m.shopClick('Панда пропуск · 499 ₽', 'Меню', 'Оплата недоступна');
	m.shopClick('Закрыть', 'Уровень', 'Назад');
	for (const count of [1,5,10,20]) m.boughtLives(count,'Меню');
};
const unopened = visit({android:true});
play(unopened);
assert.equal(unopened.window.ym,undefined);
assert.equal(unopened.listeners.appinstalled,undefined);
const local = visit({origin:'http://localhost:9000',android:true});
local.accepted();
play(local);
assert.deepEqual(actions(local),[]);
assert.equal(local.listeners.appinstalled,undefined);
assert.deepEqual(goals(web),['game_open']);
assert.equal(web.listeners.appinstalled,undefined);
// Полноэкранная вкладка остаётся браузером и не тратит первый запуск PWA.
for (const options of [{}, {android:true}, {ios:true,standalone:false}]) {
	const storage = new Map();
	const tab = visit({...options,fullscreen:true,storage});
	tab.accepted();
	tab.scripts[0].onload();
	assert.equal(actions(tab)[0][2].params['Режим запуска'],'Браузер');
	assert.deepEqual(actions(tab)[1][3],{'Режим запуска':'Браузер'});
	assert.deepEqual(goals(tab),['game_open']);
	assert.equal(storage.size,0);
	assert.equal(typeof tab.listeners.appinstalled,options.android ? 'function' : 'undefined');
}
const installer = visit({android:true});
installer.accepted();
assert.deepEqual(goals(installer),['game_open']);
installer.listeners.appinstalled();
assert.equal(installer.listeners.appinstalled,undefined);
assert.deepEqual(goals(installer),['game_open','pwa_install_android']);
for (const os of ['android','ios']) {
	const storage = new Map();
	for (const first of [true,false]) {
		const p = visit({[os]:true,pwa:true,storage});
		p.accepted();
		p.accepted();
		assert.equal(p.listeners.appinstalled,undefined);
		assert.deepEqual(goals(p),['game_open']);
		p.scripts[0].onload();
		assert.deepEqual(goals(p),first ? ['game_open','pwa_first_'+os] : ['game_open']);
	}
}
for (const options of [{ios:true,privateMode:true},{pwa:true}]) {
	const p = visit(options);
	p.accepted();
	p.scripts[0].onload();
	assert.deepEqual(goals(p),['game_open']);
}
play(web);
assert.deepEqual(goals(web),['game_open','level_complete','level_complete','booster_slot','booster_pick',
	'booster_shuffle','purchase_lives_1','purchase_lives_5','purchase_lives_10']);
const calls = actions(web);
assert.ok(calls.every(call=>call[0]===id));
assert.deepEqual(calls[2][3],{'Уровень':{'15':{'Первое':'Расстановка 2'}}});
assert.deepEqual(calls[3][3],{'Уровень':{'15':{'Повторное':'Расстановка 1'}}});
assert.deepEqual(calls[5][3],{'Уровень':27});
assert.deepEqual(calls.filter(a=>a[1]==='params').map(a=>a[2]),[
	{'Магазин':{'Панда пропуск · 499 ₽':{'Меню':'Оплата недоступна'}}},
	{'Магазин':{'Закрыть':{'Уровень':'Назад'}}}
]);
web.window.ym = () => {throw Error('blocked');};
assert.doesNotThrow(()=>play(web));
console.log('PASS 11 целей, точные параметры, согласие, PWA, повторные запуски, офлайн и блокировки');
