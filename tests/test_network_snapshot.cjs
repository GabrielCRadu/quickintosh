const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const path = require('node:path')
const net = {}
vm.runInNewContext(fs.readFileSync(path.join(__dirname, '../shell/src/services/NetworkSnapshot.js'), 'utf8'), net)

const rows = net.accessPoints(String.raw`no:99:2412:Café\: Lab\\:01\:ab:WPA2
yes:50:5200:Café\: Lab\\:02\:cd:WPA3
no:95:2412:Café\: Lab\\:03\:ef:WPA2
no:44:2400:__proto__:00:
no:49:2412:__proto__:01:
no:80:2412::ee:
no:70:2412:  spaced  :aa:
no:82:2412:constructor:dd:`)
assert.equal(rows.size, 4)
const active = rows.get("Café: Lab\\")
assert.equal(active.bssid, '02:cd')
assert.equal(active.strength, 50)
assert.equal(rows.get('__proto__').strength, 49)
assert.equal(rows.get('  spaced  ').security, '')
assert.equal(net.changed(active, {...active, strength: 54}), false)
assert.equal(net.changed(active, {...active, strength: 45}), true)
assert.equal(net.changed(active, {...active, active: false}), true)
assert.equal(net.devices('eth0:ethernet:connected:Office\nwlan0:wifi:disconnected:').wireless, true)
assert.equal(net.devices('en0:ethernet:disconnected:').wired, false)
assert.equal(net.netmask('0'), '0.0.0.0')
assert.equal(net.netmask('32'), '255.255.255.255')
for (const value of ['', '-1', '33', '3x', undefined]) assert.equal(net.netmask(value), '')
const details = net.addresses('192.0.2.6/20\n192.0.2.1\n\nauto\n2001\\:db8\\:\\:4/64\nauto\n')
assert.equal(details.ipv6, '2001:db8::4')
assert.equal(details.subnet, '255.255.240.0')
assert.equal(details.method4, 'Utilisation du DHCP')
assert.equal(net.addresses('').subnet, '')
const tr = text => text
for (const [error, reason] of [
    ['no secrets', 'password'], ['rfkill', 'radio'], ['NO SUITABLE DEVICE', 'device'],
    ['DHCP expired', 'dhcp'], ['permission denied', 'denied'], ['timed out', 'timeout'],
    ['no network with SSID', 'notfound'], ['error: other', 'unknown']
]) assert.equal(net.failure(error, false, tr).reason, reason)
assert.equal(net.failure('no secrets', true, tr).reason, 'timeout')
assert.equal(net.failure('Error: ' + 'x'.repeat(160), false, tr).message.endsWith('x'.repeat(117) + '…'), true)
const basic = net.accessPoints(String.raw`yes:85:5200:Office:12\:34\:56\:78\:90\:AB:WPA3
no:75:2412:Office\: 2:02\:34\:56\:78\:90\:AB:WPA2`)
assert.equal(basic.get('Office').bssid, '12:34:56:78:90:AB')
assert.equal(basic.get('Office').security, 'WPA3')
assert.equal(basic.get('Office: 2').bssid, '02:34:56:78:90:AB')
