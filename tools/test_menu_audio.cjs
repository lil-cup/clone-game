const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const read = file => fs.readFileSync(__dirname + '/../../clone-game-web/' + file,'utf8');
const html = read('index.html');
const code = html.slice(html.indexOf('window.pandaAudio ='), html.indexOf('// Проверяем сборку'));
assert.ok(read('index.js').includes('window.pandaAudio.open(opts)'));

function boot(allowed) {
	const events = {};
	let count = 0;
	class AudioContext {
		constructor() { count++; this.state = allowed ? 'running' : 'suspended'; }
		resume() {
			if (allowed) this.state = 'running';
			return Promise.resolve();
		}
	}
	const window = { AudioContext, addEventListener: (key, fn) => events[key] = fn };
	vm.runInNewContext(code, {window,setTimeout,clearTimeout,document:{hidden:false,addEventListener:window.addEventListener}});
	return {
		ready: button => window.pandaAudio.promptIfBlocked(button),
		open: () => window.pandaAudio.open({}),
		fake() { events.click({isTrusted:false}); },
		tap() { allowed = true; events.touchend({isTrusted:true}); },
		focus: () => events.focus(),
		count: () => count,
	};
}
const auto = boot(true);
assert.equal(auto.open().state,'running');
const loading = boot(false);
loading.tap();
assert.equal(loading.count(),1);
assert.equal(loading.open().state,'running');
assert.equal(loading.count(),1);
const menu = boot(false);
const audio = menu.open();
assert.equal(audio.state,'suspended');
const button = {hidden:true};
assert.equal(auto.ready(button), false);
assert.equal(loading.ready(button), false);
assert.equal(button.hidden, true);
assert.equal(menu.ready(button), true);
assert.equal(button.hidden, false);
menu.fake();
button.onclick({isTrusted:false});
assert.equal(button.hidden, false);
assert.equal(audio.state, 'suspended');
menu.tap();
button.onclick({isTrusted:true});
assert.equal(button.hidden, true);
assert.equal(audio.state,'running');
menu.tap();
assert.equal(menu.count(),1);
audio.state='interrupted';
menu.focus();
assert.equal(audio.state,'running');
assert.equal(menu.count(),1);
console.log('PASS menu audio: autoplay, loading gesture, menu gesture, single context');
