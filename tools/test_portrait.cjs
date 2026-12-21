// Run after export against the actual Godot loader and mobile shell.
const assert = require('node:assert/strict');
const vm = require('node:vm');
const read = name => require('node:fs').readFileSync(__dirname + '/../../clone-game-web/index.' + name, 'utf8');
assert.equal(JSON.parse(read('manifest.json')).orientation, 'portrait');
const html = read('html');
const js = read('js');
const shell = html.slice(html.indexOf('// Keep the game upright'), html.indexOf('const themeColor ='));
const input = js.split('computePosition:function')[1].split(',onKeyEvent:')[0];
const size = js.split('if(isFullscreen||wantsFullWindow){')[1].split('}const csw=')[0];
const events = {};
const listen = (key, fn) => events[key] = fn;
const root = {dataset: {}, style: {setProperty() {}}};
const window = {innerWidth:390, innerHeight:844, addEventListener:listen};
const screen = {orientation:{angle:0, addEventListener:listen}};
vm.runInNewContext(shell, {window, screen, root, isIOS:true, document:{addEventListener:listen}});
for (const [angle, x, y] of [[90,633,312],[270,211,78],[-90,211,78],[0,78,633]]) {
    window.innerWidth = angle ? 844 : 390;
    window.innerHeight = angle ? 390 : 844;
    screen.orientation.angle = angle;
    events.resize();
    const canvas = vm.runInNewContext('let width,height;' + size + ';({width,height})', {window,scale:3});
    assert.equal(canvas.width,1170);
    assert.equal(canvas.height,2532);
    const rect = {x:5,y:7,width:window.innerWidth,height:window.innerHeight};
    const evt = {clientX:x+5,clientY:y+7};
    const result = vm.runInNewContext('(function'+input+')(evt,rect)',{window,GodotConfig:{canvas},evt,rect});
    assert.ok(Math.abs(result[0]-234)<0.001 && Math.abs(result[1]-1899)<0.001);
}
assert.equal(root.dataset.turn, undefined);
console.log('PASS portrait viewport, touch coordinates and rotation reset');
