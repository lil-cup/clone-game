const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const html = fs.readFileSync(process.argv[2] || __dirname + '/../web/shell.html','utf8');
const code = html.slice(html.indexOf('window.pandaAudio ='), html.indexOf('// Диагностика P'));
const events = {}, timers = new Map(), notes = [];
let count = 0, pauses = 0, resumes = 0;
const listen = (key, fn) => events[key] = fn;
const document = {hidden:false, addEventListener:listen};
const window = {addEventListener:listen,AudioContext:class {
 constructor(){ count++; this.state='running'; this.currentTime=12; }
 addEventListener(key,fn){listen(key,fn);}
 async suspend(){ pauses++; this.state='suspended'; events.statechange(); }
 async resume(){ resumes++; this.state='running'; events.statechange(); }
}};
vm.runInNewContext(code,{document,window,clearTimeout:key=>timers.delete(key),
 setTimeout:(fn,delay)=>{timers.set(fn,delay);return fn;}});
function advance(delay) {
 for(const [fn,time] of [...timers]) if(time===delay){timers.delete(fn);fn();}
}
const api=window.pandaAudio;
const context=api.open();
api.observe(note=>notes.push(note));
function visible(value){document.hidden=!value;events.visibilitychange();}
(async()=>{
 for(let i=0;i<10;i++){
  visible(false);events.pagehide();events.focus();
  assert.equal(context.state,'suspended');
  await Promise.resolve();
  visible(true);events.pageshow();events.focus();events.focus();
  assert.equal(context.state,'running');
  context.currentTime+=.5;advance(500);context.currentTime++;advance(1000);
 }
 assert.deepEqual([count, pauses, resumes],[1,10,10]);
 visible(false);await Promise.resolve();visible(true);
 advance(500);await Promise.resolve();
 assert(notes.includes('перезапуск часы стоят'));
 assert.equal(context.state,'running');
 visible(false);await Promise.resolve();
 context.state='running';visible(true);await Promise.resolve();
 assert(notes.includes('перезапуск возврат'));
 api.restart();await Promise.resolve();
 assert(notes.includes('перезапуск вручную'));
 assert.equal(context.state,'running');
 api.restart();visible(false);await Promise.resolve();
 assert.equal(context.state,'suspended');
 visible(true);await Promise.resolve();
 assert.equal(context.state,'running');
 context.state='interrupted';events.statechange();
 assert.equal(context.state,'running');
 assert.equal(count,1);
 console.log('PASS 10 returns, duplicate focus, frozen clock, forced and manual restart, rapid hide, interruption');
})().catch(err=>{console.error(err);process.exitCode=1;});
