const assert = require('assert');
const fs = require('fs');
const vm = require('vm');
const path = require('path');

const file = path.join(__dirname, '../shell/src/ui/topbar/statusarea/StatusAreaOrder.js');
const code = fs.readFileSync(file, 'utf8').replace(/^\.pragma library\s*/, '');
const ctx = vm.createContext({ String });
vm.runInContext(code, ctx);

const defaults = Array.from(ctx.defaultOrder());
assert.strictEqual(defaults.length, 11);
assert.ok(defaults.includes('ethernet'));
assert.ok(defaults.includes('notifications'));
assert.ok(defaults.includes('battery'));
assert.ok(defaults.includes('ai'));
assert.ok(defaults.includes('clock'));
// Removed running-apps feature and upstream-only indicators stay out of itemOrder.
assert.ok(!defaults.includes('runningApps'));
assert.ok(!defaults.includes('tray'));
assert.ok(!defaults.includes('btDevices'));
assert.ok(!defaults.includes('screenSharing'));
assert.ok(!defaults.includes('stats'));
assert.ok(!defaults.includes('weather'));

// Normalize drops duplicates/unknown items and appends any missing defaults.
const normalized = Array.from(ctx.normalizeOrder(['clock', 'unknown', 'clock', 'ethernet']));
assert.strictEqual(normalized[0], 'clock');
assert.strictEqual(normalized[1], 'ethernet');
assert.strictEqual(normalized.length, defaults.length);
assert.ok(!normalized.includes('unknown'));

// Moving items up/down respects boundaries.
const movedUp = Array.from(ctx.moveItem(defaults, 'ethernet', -1));
assert.strictEqual(movedUp.indexOf('ethernet'), defaults.indexOf('ethernet') - 1);
const clampedTop = Array.from(ctx.moveItem(defaults, defaults[0], -1));
assert.deepStrictEqual(clampedTop, defaults);
const clampedBottom = Array.from(ctx.moveItem(defaults, defaults[defaults.length - 1], 1));
assert.deepStrictEqual(clampedBottom, defaults);

// Reset helper metadata checks.
assert.strictEqual(ctx.toggleKeyFor('ethernet'), 'showEthernet');
assert.strictEqual(ctx.toggleKeyFor('notifications'), 'showNotifications');
assert.strictEqual(ctx.defaultVisibleFor('display'), false);
assert.strictEqual(ctx.defaultVisibleFor('ethernet'), true);


// Dragging commits a single multi-position delta, including for hidden rows.
for (const [index, id] of defaults.entries()) {
    for (let target = 0; target < defaults.length; target++) {
        const moved = Array.from(ctx.moveItem(defaults, id, target - index));
        assert.strictEqual(moved[target], id);
        assert.deepStrictEqual(moved.filter(key => key !== id), defaults.filter(key => key !== id));
        assert.deepStrictEqual(Array.from(ctx.moveItem(moved, id, index - target)), defaults);
    }
}
console.log('PASS StatusAreaOrder');
