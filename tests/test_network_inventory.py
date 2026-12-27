"""Exercise the packaged singleton with synthetic nmcli output, offscreen."""
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import test_qml_interface as qml

SOURCE = os.environ.get('QUICKINTOSH_TEST_SOURCE')

# No host commands or network access. The first two scans see only Ethernet.
# A saved AP then appears, disappears, and returns with a different signal.
NMCLI = r'''#!/bin/sh
case "$1:${2:-}" in
 monitor:) exit 0 ;;
 radio:wifi) echo enabled ;;
 -t:-f) echo 'eth0:ethernet:connected:Wire' ;;
 -g:ACTIVE,*)
   n=0
   if test -f "$0.scan"; then read -r n < "$0.scan"; fi
   n=$((n+1))
   echo "$n" > "$0.scan"
   case "$n" in
     3) echo 'yes:75:5200:Lab:AB:WPA2'; echo 'no:60:2412:Guest:CD:' ;;
     6) echo 'yes:90:5200:Lab:AB:WPA2' ;;
   esac ;;
 -g:IP4.ADDRESS,*)
   echo "$@" >> "$0.details"
   sleep .06
   if test "$5" = uuid; then echo '192.0.2.2/24'; else echo '192.0.2.4/16'; fi
   echo 192.0.2.1; echo; echo auto; echo; echo auto ;;
 *) echo unexpected >> "$0.error"; exit 1 ;;
esac
'''

QML = '''import QtQuick
import Quickshell
import qs.services
Scope {
    id: test
    property int step: 0
    property var network: NetworkManager
    property int quiet: 0
    property int previous: 0
    property var original
    Timer {
        interval: 40
        running: true
        repeat: true
        onTriggered: {
            const n = test.network
            if (n.reading) { test.quiet = 0; return }
            if (++test.quiet < 3) return
            test.quiet = 0
            if (test.step === 6) {
                if (n.active !== test.original || n.active.strength !== 90) { Qt.exit(5); return }
                n.updateNearby("yes:96:5200:Lab:AB:WPA2")
                if (n.active !== test.original || n.active.strength !== 96) { Qt.exit(6); return }
                test.step++
                return
            }
            if (test.step === 8) {
                if (n.detailsLoading) return
                if (n.detailsIPv4 !== "192.0.2.4" || n.detailsSubnet !== "255.255.0.0") { Qt.exit(3); return }
                n.fetchConnectionDetails("Lab")
                n.clearConnectionDetails()
                test.step++
                return
            }
            if (test.step === 9) {
                if (n.detailsSSID || n.detailsIPv4 || n.detailsLoading) { Qt.exit(4); return }
                console.log("INVENTORY_OK")
                Qt.quit()
                return
            }
            if (test.step === 7) {
                n.fetchConnectionDetails("Lab")
                n.fetchConnectionDetails("Guest")
                test.step++
                return
            }
            const saved = n.networksKnown
            const queries = n.profileReads - test.previous
            test.previous = n.profileReads
            console.log("PROFILE_READS", test.step, queries)
            const expected = [0, 0, 2, 0, 0, 1][test.step]
            if (!n.ethernetConnected || !n.wifiEnabled || n.networks.length !== expected
                || saved.length !== (expected ? 1 : 0)
                || (expected && (n.active !== saved[0] || saved[0].ssid !== "Lab"
                    || saved[0].strength !== (test.step === 2 ? 75 : 90)))) {
                console.error("INVENTORY_MISMATCH", test.step, n.networks.length, saved.length)
                Qt.exit(2)
                return
            }
            if (++test.step === 6) {
                test.original = n.active
                n.updateNearby("no:99:2412:Lab:CD:WPA2\\nyes:92:5200:Lab:AB:WPA2")
                return
            }
            if (test.step === 2) n.attach()
            if (test.step === 4) n.detach()
            if (test.step === 5) n.attach()
            n.refresh()
        }
    }
}
'''


def write_service_stubs(services):
    (services / "Retry.qml").write_bytes((Path(SOURCE) / "services/Retry.qml").read_bytes())
    (services / 'qmldir').write_text(
        'Retry Retry.qml\nsingleton NetworkManager NetworkManager.qml\nsingleton I18n I18n.qml\n')
    (services / 'I18n.qml').write_text(
        'pragma Singleton\nimport QtQuick\nQtObject { property string lang: "en"; function tr(t){return t} }')


@unittest.skipUnless(SOURCE and qml.QS, 'Requires packaged shell and Quickshell')
class Inventory(unittest.TestCase):
    def test_empty_inventory_and_adapter_return(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            services = root / 'services'
            services.mkdir()
            write_service_stubs(services)
            source = (Path(SOURCE) / 'services/NetworkManager.qml').read_text()
            source = source.replace('    id: root', """    id: root
    readonly property bool reading: nearby.running || _getKnown.running || adapters.running || profileBatch.running
    function attach() { adapterPresent = true }
    function detach() { adapterPresent = false }
    property int profileReads: 0
    Connections { target: _getKnown; function onRunningChanged() {
        if (_getKnown.running) root.profileReads++
    }}""", 1)
            (services / 'NetworkSnapshot.js').write_bytes((Path(SOURCE) / 'services/NetworkSnapshot.js').read_bytes())
            (services / 'NetworkManager.qml').write_text(source)
            (services / 'wifi_profiles.py').write_text("""from pathlib import Path
with (Path(__file__).parent.parent / 'nmcli.known').open('a') as log:
    print('read', file=log)
print('[{"ssid":"Lab","active":true,"uuid":"fixture"}]')
""")
            monitor = root / 'gdbus'
            monitor.write_text('#!/bin/sh\nexec sleep 6\n')
            monitor.chmod(0o700)
            (services / 'lock-network-status.py').write_text('print(\'{"kind":"ethernet"}\')\n')
            fake = root / 'nmcli'
            fake.write_text(NMCLI)
            fake.chmod(0o700)
            with patch.dict(os.environ, {'PATH': directory + ':' + os.environ['PATH']}):
                result = qml.Interface.run_qml(self, directory, QML)
            self.assertIn('INVENTORY_OK', result)
            self.assertNotRegex(result, 'TypeError|ReferenceError|Binding loop')
            self.assertFalse((root / 'nmcli.error').exists())
            self.assertEqual((root / 'nmcli.scan').read_text().strip(), '6')
            details = (root / 'nmcli.details').read_text().splitlines()
            self.assertEqual([line.split()[-2:] for line in details],
                             [['uuid', 'fixture'], ['id', 'Guest'], ['uuid', 'fixture']])
            counts = [int(line.split()[-1]) for line in result.splitlines()
                      if 'PROFILE_READS' in line]
            self.assertEqual(len(counts), 6, result)
            self.assertEqual([counts[i] for i in (0, 1, 4)], [0, 0, 0], counts)
            self.assertTrue(all(counts[i] >= 1 for i in (2, 3, 5)), counts)
            self.assertEqual(sum(counts) + 2, len((root / 'nmcli.known').read_text().splitlines()))

    def test_connection_actions(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            services = root / 'services'
            services.mkdir()
            for name in ('NetworkManager.qml', 'NetworkSnapshot.js', 'wifi-action.sh'):
                (services / name).write_bytes((Path(SOURCE) / 'services' / name).read_bytes())
            write_service_stubs(services)
            (services / 'lock-network-status.py').write_text('print(\'{"kind":"wifi"}\')\n')
            (services / 'wifi_profiles.py').write_text(
                'print(\'[{"ssid":"Lab","active":true,"uuid":"known"}]\')\n')
            fake = root / 'nmcli'
            fake.write_text(r'''#!/bin/sh
set -eu
test -z "${QUICKINTOSH_WIFI_KEY:-}" || exit 80
case "$1:${2:-}" in
 monitor:*) exec sleep 9 ;;
 radio:wifi) echo enabled ;;
 -t:-f)
    if test "$3" = UUID,TYPE; then
        echo 'wire:802-3-ethernet'
        echo 'known:802-11-wireless'
        echo 'other:802-11-wireless'
    else echo 'wifi0:wifi:connected:Lab'; fi ;;
 -g:ACTIVE,*) echo 'yes:70:5200:Lab:AB:WPA2' ;;
 -e:no) if test "$8" = known; then echo Lab; else echo Office; fi ;;
 --wait:25)
    case "$3" in
     connection)
        test "$6" = known || exit 81
        if test "$#" = 6; then echo prompt >> "$0.events"; echo "Error: no secrets" >&2; exit 4; fi
        test "$7" = passwd-file
        test "$(cat "$8")" = "802-11-wireless-security.psk:fixture only"
        echo retry >> "$0.events" ;;
     device)
        test "$6" = "Guest: 'HQ'" || exit 82
        echo open >> "$0.events"
        echo "Error: no network with SSID" >&2
        exit 10 ;;
    esac ;;
 connection:down|connection:delete)
    test "$3" = uuid && test "$4" = known || exit 83
    echo "$2" >> "$0.events" ;;
 *) exit 84 ;;
esac
''')
            fake.chmod(0o700)
            monitor = root / 'gdbus'
            monitor.write_text('#!/bin/sh\nexec sleep 9\n')
            monitor.chmod(0o700)
            with patch.dict(os.environ, {'PATH': directory + ':' + os.environ['PATH']}):
                result = qml.Interface.run_qml(self, directory, '''import QtQuick
import Quickshell
import qs.services
Scope {
    id: test
    property var service: NetworkManager
    property int step: 0
    property int prompts: 0
    property string failed: ""
    Connections {
        target: test.service
        function onPasswordRequired(ssid) { if (ssid === "Lab") ++test.prompts }
        function onConnectionFailed(ssid, reason, message) { test.failed = reason }
    }
    Timer {
        interval: 60
        running: true
        repeat: true
        onTriggered: {
            const n = test.service
            if (!n.active || !n.profilesReady || n.busy) return
            switch (++test.step) {
            case 1:
                n.connectToNetwork("Lab", "")
                n.forgetNetwork("Lab")
                if (!n.busy) Qt.exit(2)
                break
            case 2:
                if (test.prompts !== 1 || !n.failureMessage("Lab")) { Qt.exit(3); return }
                n.connectToNetwork("Lab", "fixture only")
                break
            case 3:
                if (n.failureMessage("Lab") || test.failed) { Qt.exit(4); return }
                n.connectToNetwork("Guest: 'HQ'", "")
                break
            case 4:
                if (test.failed !== "notfound") { Qt.exit(5); return }
                n.disconnectFromNetwork()
                break
            case 5:
                if (n.holdUntil < Date.now() + 290000) { Qt.exit(6); return }
                n.forgetNetwork("Lab")
                break
            case 6:
                console.log("ACTIONS_OK")
                Qt.quit()
            }
        }
    }
}''')
            self.assertIn("ACTIONS_OK", result)
            self.assertNotRegex(result, "TypeError|ReferenceError|Binding loop")
            self.assertEqual((root / 'nmcli.events').read_text().splitlines(),
                             ['prompt', 'retry', 'open', 'down', 'delete'])
