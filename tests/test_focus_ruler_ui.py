"""The focus timer: its ruler goes to the minute under the pointer, and its tabs leave a running phase alone."""
from pathlib import Path
import argparse
import json
import os
import subprocess
import tempfile

SCENE = '''import QtQuick
import QtTest
import Quickshell
import 'island-shelf'
import qs.services
ShellRoot {
 id: qa
 property int step: 0
 property double left: 0
 TestCase { id: mouse; when: false; name: 'Pointer' }
 function check(ok, what) { if (!ok) { console.error('FOCUS_FAIL', what); Qt.exit(1) } }
 function find(item, matches) {
  if (matches(item)) return item
  for (const child of item.children || []) { const hit = find(child, matches); if (hit) return hit }
  return null
 }
 function button(...names) { return find(shelf, item => names.includes(item.accessibleLabel)) }
 function press(item) { mouse.mouseClick(item, item.width / 2, item.height / 2) }
 FloatingWindow { implicitWidth: 380; implicitHeight: 220; color: 'black'; ShelfFocus { id: shelf; anchors.fill: parent } }
 Timer { interval: 350; running: true; repeat: true; onTriggered: {
  const line = qa.find(shelf, item => item.objectName === 'shelf-ruler-pointer'), middle = line.width / 2, y = line.height / 2
  switch (qa.step++) {
  case 0: mouse.mouseClick(line, middle, y); qa.check(PomodoroState.workMinutes === 25, 'the middle is the chosen minute ' + PomodoroState.workMinutes); break
  case 1: mouse.mouseClick(line, middle + 35, y); qa.check(PomodoroState.workMinutes === 30, 'five lines to the right ' + PomodoroState.workMinutes); break
  case 2: mouse.mouseClick(line, middle - 70, y); qa.check(PomodoroState.workMinutes === 20 && PomodoroState.remainingMs === 1200000, 'ten to the left ' + PomodoroState.workMinutes); break
  case 3:
   mouse.mousePress(line, middle, y)
   for (let x = 7; x <= 70; x += 7) mouse.mouseMove(line, middle - x, y, 0, Qt.LeftButton)
   mouse.mouseRelease(line, middle - 70, y)
   qa.check(PomodoroState.workMinutes === 30, 'dragged ten minutes ' + PomodoroState.workMinutes)
   qa.check(ShelfState.interactionCount === 0, 'released')
   break
  case 4: for (let i = 0; i < 4; i++) mouse.mouseClick(line, 1, y); qa.check(PomodoroState.workMinutes === 1, 'never below one ' + PomodoroState.workMinutes); break
  case 5: PomodoroState.setMinutes('work', 25); qa.press(qa.button('Start timer')); qa.check(PomodoroState.running, 'runs'); break
  case 6:
   qa.press(qa.button('Break')); qa.check(PomodoroState.running && PomodoroState.phase === 'work', 'focus goes on behind the break')
   mouse.mouseClick(line, middle + 14, y); qa.check(PomodoroState.breakMinutes === 7 && PomodoroState.workMinutes === 25 && PomodoroState.running, 'the break is set meanwhile')
   break
  case 7:
   qa.press(qa.button('Focus')); qa.check(PomodoroState.running && PomodoroState.remainingMs < 1500000, 'neither stopped nor reset')
   mouse.mouseClick(line, middle + 35, y); qa.check(PomodoroState.workMinutes === 25, 'a running phase keeps its length')
   break
  case 8:
   qa.press(qa.button('Break')); qa.press(qa.button('Start timer')); qa.left = PomodoroState.leftFor('work')
   qa.check(PomodoroState.phase === 'break' && PomodoroState.running && qa.left > 1490000 && qa.left < 1500000, 'the break runs, focus waits ' + qa.left)
   break
  case 9:
   qa.press(qa.button('Focus')); qa.press(qa.button('Start timer'))
   qa.check(PomodoroState.phase === 'work' && PomodoroState.remainingMs === qa.left && PomodoroState.leftFor('break') < 420000, 'both go on where they were')
   break
  case 10:
   qa.press(qa.button('Break')); qa.press(qa.button('Reset timer'))
   qa.check(PomodoroState.running && PomodoroState.phase === 'work' && PomodoroState.leftFor('break') === 420000, 'reset is for what is shown')
   qa.press(qa.button('Focus')); qa.press(qa.button('Reset timer')); qa.check(!PomodoroState.running && PomodoroState.remainingMs === 1500000, 'reset focus')
   PomodoroState.skip(); break
  case 11: qa.check(PomodoroState.phase === 'break' && shelf.viewed === 'break', 'the next phase is shown'); shelf.grabToImage(image => { image.saveToFile(Quickshell.env('FOCUS_PICTURE')); console.log('FOCUS_OK'); Qt.quit() })
  }
 } }
}'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('source', 'environment', 'output'):
        parser.add_argument('--' + name, type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, **json.loads(args.environment.read_text()))
    assert env['XDG_RUNTIME_DIR'].startswith('/tmp/qi-i-')
    with tempfile.TemporaryDirectory(prefix='qi-focus-') as home:
        app = Path(home) / 'app'
        app.mkdir()
        for item in args.source.iterdir():
            if item.name != 'shell.qml':
                (app / item.name).symlink_to(item)
        (app / 'shell.qml').write_text(SCENE)
        env.update(HOME=home, XDG_CONFIG_HOME=home + '/.config', XDG_CACHE_HOME=home + '/cache', XDG_STATE_HOME=home + '/state', XDG_DATA_HOME=home + '/data',
                   DBUS_SESSION_BUS_ADDRESS='unix:path=/nonexistent', DBUS_SYSTEM_BUS_ADDRESS='unix:path=/nonexistent')
        env.pop('DISPLAY', None)
        env['FOCUS_PICTURE'] = str(args.output / 'focus.png')
        result = subprocess.run([env['QUICKINTOSH_TEST_QS'], '-p', str(app)], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=40)
        assert result.returncode == 0 and 'FOCUS_OK' in result.stdout, result.stdout[-3000:]
        for problem in ('FOCUS_FAIL', 'TypeError', 'ReferenceError', 'Binding loop'):
            assert problem not in result.stdout, result.stdout[-3000:]
    print('PASS focus ruler and tabs')


if __name__ == '__main__':
    main()
