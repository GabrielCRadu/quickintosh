const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const file = path.join(__dirname, '../shell/src/services/InstallReport.js');
const report = vm.runInNewContext(fs.readFileSync(file, 'utf8').replace('.pragma library', '') +
    '\n;({summarize, plain, severity, readPlan, outcome})');

for (const invalid of ['', '{', 'null', '[]', '{}', '{"supported":"false"}',
        '{"supported":true,"repo":"jq"}', '{"supported":true,"skipped":{}}'])
    assert.equal(report.readPlan(invalid), null);
assert.equal(report.readPlan('{"supported":false}').supported, false);
assert.equal(report.summarize(null, []).missing, 0);
const snapshot = report.summarize({
    supported: true, have: ['first', 'present', 'first'], repo: ['jq', 'second', 'first'],
    skipped: ['present|system', 'jq|manual', 'third|manual']
}, [{pkgs: ['jq', 'present']}]);
assert.equal(snapshot.states.get('present'), 'installed');
assert.equal(snapshot.states.get('jq'), 'skipped');
assert.equal(snapshot.states.get('second'), 'install');
assert.equal(snapshot.missing, 3);
assert.deepEqual([...snapshot.extra], ['first', 'second']);
assert.equal(report.plain('\x1b[1;32m[ok] done\x1b[0m\r'), '[ok] done');
for (const [line, level] of [['  [ok] done', 'ok'], ['==> update', 'step'], [' - data', 'dim'],
        ['  [..] progress', 'dim'], [' [!!] check', 'warn'], ['missing: jq', 'warn'],
        ['falta: jq', 'warn'], ['indisponible', 'warn'], ['description', 'n']])
    assert.equal(report.severity(line), level);
for (const [code, expected] of [[0, 'ok'], [1, 'failed'], [126, 'cancelled'], [127, 'cancelled'], [137, 'failed']])
    assert.equal(report.outcome(code), expected);
console.log('Installer plan, package precedence, log levels and process results passed');
