"""Only English and the chosen language stay loaded, and a change is complete before the next frame."""
import json, tempfile, unittest
from pathlib import Path
import test_qml_interface as qml

SHELL = qml.ROOT / 'shell/src'


@unittest.skipUnless(qml.QS, 'Set QUICKINTOSH_TEST_QS')
class Catalogs(unittest.TestCase):
    def test_a_language_is_read_when_chosen(self):
        tables = {code: json.loads((SHELL / f'assets/i18n/{code}.json').read_text()) for code in ('en', 'es', 'pt_BR')}
        key = next(key for key, text in tables['pt_BR'].items() if isinstance(text, str) and '::' not in key
                   and len({str(table.get(key)) for table in tables.values()}) == 3)
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'assets').symlink_to(SHELL / 'assets')
            (root / 'services').mkdir()
            (root / 'services/I18n.qml').symlink_to(SHELL / 'services/I18n.qml')
            (root / 'services/qmldir').write_text('module qs.services\nsingleton I18n I18n.qml\nsingleton ShellConfig ShellConfig.qml\n')
            (root / 'services/ShellConfig.qml').write_text(
                'pragma Singleton\nimport QtQuick\nQtObject{property var options:({general:general});property QtObject general:QtObject{property string language:"pt_BR"}}')
            output = qml.Interface.run_qml(self, directory, '''import QtQuick
import Quickshell
import qs.services
Scope{
 id:root
 readonly property string key:''' + json.dumps(key) + '''
 readonly property string shown:I18n.tr(key)
 function report(name){console.log("CATALOG",JSON.stringify([name,root.shown,I18n.ready,Object.keys(I18n.tables).sort()]))}
 Timer{interval:100;running:true;onTriggered:{
  root.report("start")
  ShellConfig.options.general.language="es";root.report("changed")
  ShellConfig.options.general.language="en";root.report("english")
  ShellConfig.options.general.language="pt_BR";root.report("back");Qt.quit()
 }}
}''')
        seen = {row[0]: row[1:] for row in (json.loads(line.split('CATALOG ')[1].split('\x1b')[0]) for line in output.splitlines() if 'CATALOG ' in line)}
        self.assertEqual(seen['start'], [tables['pt_BR'][key], True, ['en', 'pt_BR']])
        self.assertEqual(seen['changed'][:2], [tables['es'][key], True])
        self.assertEqual(seen['english'][:2], [tables['en'].get(key, key), True])
        self.assertEqual(seen['back'][:2], [tables['pt_BR'][key], True])


if __name__ == '__main__':
    unittest.main()
