import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';

const html = readFileSync(new URL('./panel.html', import.meta.url), 'utf8');
const elements = Object.fromEntries(['sync', 'screen', 'level', 'status', 'value', 'dot'].map(id => [id, {
  events: {}, attributes: {},
  addEventListener(event, listener) { this.events[event] = listener; },
  setAttribute(name, value) { this.attributes[name] = value; },
}]));
let state = {enabled: true, ready: true, level: 0, message: 'Sync on'};
const mutations = [];
const context = vm.createContext({
  document: {querySelector: selector => elements[selector.slice(1)]},
  setInterval() {},
  setTimeout(done) { setImmediate(done); },
  async fetch(path, options) {
    if (options) {
      const body = JSON.parse(options.body);
      mutations.push({path, body});
      if (path === '/api/level') state.level = body.level;
    }
    return {ok: true, async json() { return {...state}; }};
  },
});
vm.runInContext(html.match(/<script>([\s\S]*?)<\/script>/)[1], context);
await new Promise(resolve => setImmediate(resolve));
assert.equal(elements.level.value, 25, 'neutral must appear a quarter along the slider');
assert.equal(elements.screen.disabled, false);
assert.equal(elements.value.textContent, '0%');
for (const [glow, expected] of [[-1, '−100%'], [.9999, '99%'], [1, '100%']]) {
  state.level = glow;
  await context.refresh();
  assert.equal(elements.value.textContent, expected);
  assert.equal(elements.level.attributes['aria-valuetext'], expected + ' brightness');
}
state.level = 0;
for (const [position, glow] of [[0, -1], [25, 0], [100, 1], [62.5, .5]]) {
  assert.equal(context.toGlow(position), glow);
  assert.equal(context.toPosition(glow), position);
}
for (let position = 1; position <= 100; position++) {
  assert.ok(context.toGlow(position) > context.toGlow(position - 1));
}
elements.level.value = '70';
elements.level.events.input();
assert.equal(elements.value.textContent, '60%');
assert.deepEqual(mutations.at(-1), {path: '/api/level', body: {level: .6, live: true}}, 'drag sends a live value');
elements.level.value = '25';
elements.level.events.input();
elements.level.value = '70';
elements.level.events.input();
await elements.level.events.change();
assert.ok(mutations.filter(m => m.body.live).length <= 2, 'live updates coalesce to the latest value');
assert.deepEqual(mutations.pop(), {path: '/api/level', body: {level: .6}});
await elements.screen.events.click();
assert.deepEqual(mutations.pop(), {path: '/api/screen', body: {}});
state.enabled = false;
state.ready = false;
await context.refresh();
assert.equal(elements.dot.className, '');
assert.equal(elements.value.textContent, '', 'no readout while sync is off');
assert.equal(elements.status.textContent, 'Sync off');
assert.equal(elements.screen.disabled, true);
assert.equal(elements.level.disabled, true);
console.log('Hue panel: slider mapping, live throttled brightness, saved gamma, screen action and disabled controls pass');
