// The full-screen Launchpad without its drawing: layout, pages, folders, search and the saved file.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const context = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(__dirname, '../shell/src/launchpad/LaunchpadModel.js'), 'utf8'), context);
const call = (name, ...values) => JSON.parse(JSON.stringify(vm.runInContext(name, context)(...values)) ?? 'null');
const near = (value, expected, slack, what) => assert.ok(Math.abs(value - expected) <= slack, `${what}: ${value} instead of ${expected}`);

// Sizes measured in captures of macOS: width, height, top of the Dock from below, notch, column, row, icon, first icon's height.
// The Dock is where the captures have the dots, 46 points above it.
for (const [width, height, dots, notch, column, row, icon, first] of [
    [1280, 720, 618, 0, 157, 107, 56, 107],
    [1280, 800, 686.6, 0, 157, 119.8, 70, 110],
    [1512, 982, 861.6, 32, 173, 146.6, 98, 152.7],
    [1920, 1080, 974, 0, 215, 174, 122, 135.5]]) {
    const m = call('metrics', width, height, {bottom: height - dots - 46, top: notch});
    const name = `${width}x${height}`;
    near(m.column, column, 4, name + ' column');
    near(m.row, row, 2, name + ' row');
    near(m.icon, icon, 3, name + ' icon');
    near(call('place', m, 0).y, first, 6, name + ' first icon');
    near(m.left + 3.5 * m.column, width / 2, .01, name + ' centre');
}

// Any screen: everything fits, names have room, nothing overlaps.
for (const [width, height] of [[800, 600], [1024, 768], [1366, 768], [2560, 1080], [3840, 2160], [1080, 1920], [1200, 1920], [720, 1280]])
    for (const insets of [{}, {bottom: 82}, {left: 82}, {right: 120}]) {
        const m = call('metrics', width, height, insets), name = JSON.stringify([width, height, insets]);
        assert.equal(m.columns * m.rows, 35, name);
        const last = call('place', m, 34), first = call('place', m, 0);
        assert.ok(first.x - m.column / 2 >= (insets.left || 0), name);
        assert.ok(last.x + m.column / 2 <= width - (insets.right || 0), name);
        assert.ok(last.y + m.icon / 2 + 18 < m.dots - 4, name);
        assert.ok(first.y - m.icon / 2 > m.fieldTop + 25, name);
        assert.ok(m.icon < m.column && m.icon + 18 < m.row, name);
        const panel = call('folderPanel', m, 99);
        assert.ok(panel.y >= 48 && panel.y + panel.height <= height, name);
    }

// Every place is found again under its icon and its name, and not in the gaps or beyond the grid.
const m = call('metrics', 1920, 1080, {bottom: 82});
for (let i = 0; i < 35; ++i) {
    const at = call('place', m, i);
    for (const dy of [0, m.icon / 2 + 10]) {
        const hit = call('hit', m, at.x, at.y + dy);
        assert.equal(hit.index, i);
        assert.equal(hit.item, true);
        assert.equal(hit.icon, dy === 0);
    }
    assert.equal(call('hit', m, at.x + m.column / 2, at.y).item, false);
}
assert.equal(call('hit', m, 5, 500).inside, false);
assert.equal(call('hit', m, 1900, 5000).index, 34);

// Fewer results than columns stand in the middle; more start at the left.
near(call('resultPlace', m, 0, 1).x, 960, .01, 'one result');
near((call('resultPlace', m, 0, 2).x + call('resultPlace', m, 1, 2).x) / 2, 960, .01, 'two results');
assert.deepEqual(call('resultPlace', m, 0, 7), call('place', m, 0));
// An open folder keeps the columns of the page and is as tall as its rows.
const small = call('folderPanel', m, 9), full = call('folderPanel', m, 80);
assert.deepEqual([small.rows, full.rows, call('folderPanel', m, 1).rows], [2, 5, 1]);
near(small.x + small.width / 2, 960, .01, 'folder');
near(call('folderPlace', m, small, 0).x, call('place', m, 0).x, .01, 'folder column');

const ids = (from, count) => Array.from({length: count}, (_, i) => 'app' + (from + i));
const key = item => typeof item === 'string' ? item : 'folder:' + item.folder;
const view = pages => pages.map(page => page.map(key));
const flat = pages => call('ids', pages).sort();

// First use: 35 to a page. Later ones go after the last, and the rest keeps its place.
let pages = call('add', [], ids(0, 80)).pages;
assert.deepEqual(pages.map(page => page.length), [35, 35, 10]);
assert.equal(call('add', pages, ids(0, 80)).fresh.length, 0);
let added = call('add', pages, [...ids(0, 80), 'new']);
assert.deepEqual(added.fresh, ['new']);
assert.equal(added.pages[2][10], 'new');

// What is not installed is not shown, but its place is remembered.
const installed = ids(0, 80).filter(id => id !== 'app3');
assert.equal(call('shown', pages, installed)[0][3], 'app4');
assert.equal(call('shown', pages, installed)[0].length, 34);
assert.deepEqual(call('shown', pages, ids(0, 80)), pages);
assert.equal(call('shown', pages, ids(0, 5)).length, 1, 'pages without anything are not shown');

// A full page gives its last place to the next one; a page may also stay short.
let moved = call('move', pages, 'app75', 0, 2);
assert.deepEqual(moved.map(page => page.length), [35, 35, 10]);
assert.equal(moved[0][2], 'app75');
assert.equal(moved[1][0], 'app34');
assert.deepEqual(flat(moved), flat(pages));
moved = call('move', pages, 'app0', 1, 0);
assert.deepEqual(moved.map(page => page.length), [34, 35, 11]);
// To a new page, and back: the page that is left empty goes away when it is dropped.
moved = call('move', pages, 'app0', 3, 0);
assert.deepEqual(view(moved)[3], ['app0']);
moved = call('move', moved, 'app0', 0, 0);
assert.equal(moved.length, 4);
assert.deepEqual(call('settle', moved), pages);
assert.deepEqual(call('move', pages, 'missing', 0, 0), pages);

// Folders.
let made = call('combine', pages, 'app5', 'app1', 'Games');
assert.equal(made.folder, 1);
assert.deepEqual(made.pages[0][1], {folder: 1, name: 'Games', apps: ['app1', 'app5']});
assert.equal(made.pages[0].length, 34);
let more = call('combine', made.pages, 'app70', 'folder:1', '');
assert.deepEqual(more.pages[0][1].apps, ['app1', 'app5', 'app70']);
assert.equal(call('combine', more.pages, 'app9', 'app8', 'Other').folder, 2);
assert.equal(call('combine', more.pages, 'folder:1', 'app8', 'x').folder, 0, 'a folder does not go into another');
assert.equal(call('combine', pages, 'app1', 'app1', 'x').folder, 0);
assert.deepEqual(call('find', more.pages, 'app5'), {page: 0, index: 1, item: 'app5', folder: 1});
assert.deepEqual(call('moveInFolder', more.pages, 1, 'app70', 0)[0][1].apps, ['app70', 'app1', 'app5']);
assert.deepEqual(call('moveInFolder', more.pages, 1, 'app20', 0), more.pages);
assert.equal(call('folder', call('rename', more.pages, 1, 'Jogos'), 1).name, 'Jogos');
assert.deepEqual(flat(more.pages), flat(pages));
// A folder stays with one application and goes with the last one.
let out = call('move', more.pages, 'app5', 0, 0);
out = call('move', out, 'app70', 0, 0);
assert.deepEqual(call('folder', call('settle', out), 1).apps, ['app1']);
out = call('settle', call('move', out, 'app1', 0, 0));
assert.equal(call('folder', out, 1), null);
assert.deepEqual(flat(out), flat(pages));
// The applications of a folder that are not installed do not show, and a folder without any is not there.
assert.equal(call('folder', call('shown', made.pages, ids(6, 60)), 1), null);

// The saved file: read as written, and repaired when something else wrote it.
const saved = call('write', more.pages, ['app7']);
assert.deepEqual(call('read', saved), {pages: more.pages, fresh: ['app7']});
for (const bad of ['', 'x', 'null', '[]', '{"pages":5}', '{"pages":[5,null]}']) assert.deepEqual(call('read', bad), {pages: [], fresh: []}, bad);
const repaired = call('read', JSON.stringify({pages: [['a', 'a', 7, {folder: 1, name: 'X', apps: ['a', 'b']}, {folder: 1, apps: ['c']}, {folder: 'z', apps: []}], []], fresh: ['zz', 'b']}));
assert.deepEqual(repaired, {pages: [['a', {folder: 1, name: 'X', apps: ['b']}, {folder: 2, name: '', apps: ['c']}]], fresh: ['b']});

// Searching, as in macOS: starts of names, then of words, then initials; accents do not matter.
const named = names => names.map((name, i) => ({id: 'i' + i, name}));
const search = (names, text) => call('search', named(names), text).map(id => names[id.slice(1)]);
const names = ['GarageBand', 'Google Chrome', 'App Store', 'Calculadora', 'Câmera', 'System Settings', 'LibreOffice Calc', 'Zoom', 'Alça'];
assert.deepEqual(search(names, 'ca'), ['Calculadora', 'Câmera', 'LibreOffice Calc']);
assert.deepEqual(search(names, 'gb'), ['GarageBand']);
assert.deepEqual(search(names, 'gc'), ['Google Chrome']);
assert.deepEqual(search(names, 'store'), ['App Store']);
assert.deepEqual(search(names, 'camera'), ['Câmera']);
assert.deepEqual(search(names, 'sett'), ['System Settings']);
assert.deepEqual(search(names, 'band'), ['GarageBand']);
assert.deepEqual(search(names, 'rage'), ['GarageBand'], 'inside a word when nothing else has it');
assert.deepEqual(search(names, 'qqq'), []);
assert.deepEqual(search(names, '  '), []);

assert.deepEqual(['b', 'GIMP', 'Ábaco', 'GarageBand'].map(name => ({id: name, name})).sort(vm.runInContext('byName', context)).map(app => app.name), ['Ábaco', 'b', 'GarageBand', 'GIMP']);

// Arrow keys: across the row, to the next page at the ends, and down to a shorter last row.
assert.deepEqual(call('step', -1, 10, 7, 1, 0), {index: 0, page: 0});
assert.deepEqual(call('step', 9, 10, 7, 1, 0), {index: 9, page: 1});
assert.deepEqual(call('step', 0, 10, 7, -1, 0), {index: 0, page: -1});
assert.deepEqual(call('step', 5, 10, 7, 0, 1), {index: 9, page: 0});
assert.deepEqual(call('step', 9, 10, 7, 0, 1), {index: 9, page: 0});
assert.deepEqual(call('step', 9, 10, 7, 0, -1), {index: 2, page: 0});

// Swipes: far enough, or short and quick, turn one page; a slow short one comes back; the ends give way a little.
assert.equal(call('rest', 1.6, 1, 0, 4), 2);
assert.equal(call('rest', 1.15, 1, 2, 4), 2);
assert.equal(call('rest', 1.15, 1, 0, 4), 1);
assert.equal(call('rest', .85, 1, -2, 4), 0);
assert.equal(call('rest', 1.2, 1, -2, 4), 1, 'turned back before it was let go');
assert.equal(call('rest', 3.2, 3, 2, 4), 3);
assert.equal(call('pull', 1.3, 3), 1.3);
assert.ok(call('pull', -.5, 3) > -.25 && call('pull', -.5, 3) < 0);
assert.ok(call('pull', 2.5, 3) < 2.25 && call('pull', 2.5, 3) > 2);
console.log('PASS full-screen Launchpad: layout, pages, folders, search, saved file');
