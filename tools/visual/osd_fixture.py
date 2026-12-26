"""Feed simulated devices to the packaged indicators without touching real hardware."""
from pathlib import Path
import re


def prepare(origin: Path, target: Path):
    common = origin / 'IndicatorPanel.qml'
    if common.exists():
        (target / common.name).unlink()
        panel = common.read_text()
        start = panel.index('    Loader {')
        end = panel.index('    readonly property var glassSource')
        (target / common.name).write_text(panel[:start] + '''
    readonly property alias reviewFrame: capture
    Item {
        id: capture
        width: window.device ? 324 : parent.width
        height: parent.height
''' + panel[start:end] + '}\n' + panel[end:])
    for name in ('OSD.qml', 'BatteryOSD.qml', 'BTBatteryPopup.qml'):
        text = (origin / name).read_text()
        extra = ' readonly property var reviewWindow: _panelLoader.item\n'
        if name == 'OSD.qml':
            extra += '''
    property QtObject sink: QtObject {
        property var properties: ({"node.description": "Studio speakers"})
        property QtObject audio: QtObject {
            property bool muted: false
            property real volume: 0.25
        }
    }
'''
            text = re.sub(r'PwObjectTracker\s*\{[^}]*\}', '', text)
            text = text.replace('Pipewire.defaultAudioSink', 'root.sink')
            text = text.replace('BrightnessController.value', '0.5')
            text = text.replace('BrightnessController.refresh()', '').replace('_kbdInitProc.running = true', '')
        elif name == 'BatteryOSD.qml':
            extra += '''
    property QtObject testBattery: QtObject {
        property bool isLaptopBattery: true
        property real percentage: 0.55
        property int state: UPowerDeviceState.Discharging
        property string model: "Review battery"
    }
    property var devices: [testBattery]
'''
            text = text.replace('UPower.devices.values', 'root.devices')
        if name != 'OSD.qml':
            (target / name).unlink()
            # Keep the transparent endpoint alive for the last grab.
            text = re.sub(r'interval:\s*220\b', 'interval: 221', text)
        if common.exists() and 'IndicatorPanel {' in text:
            (target / name).write_text(text.replace('id: root', 'id: root\n' + extra, 1))
            continue
        # The native contentItem has no QML engine. Capture an unscaled wrapper.
        start = text.index('BackgroundEffect.blurRegion:' if name == 'BTBatteryPopup.qml' else 'GlassBackdrop {')
        if name == 'BTBatteryPopup.qml':
            start = text.index('Item {', start)
        end = [m.start() for m in re.finditer(r'^            \}$', text, re.M)][-1]
        text = (text[:start] + 'readonly property alias reviewFrame: capture\n'
                + 'Item { id: capture; width: implicitWidthOverride; height: parent.height; '
                + 'readonly property real implicitWidthOverride: ' + ('324' if name == 'BTBatteryPopup.qml' else 'parent.width')
                + '\n' + text[start:end] + '}\n' + text[end:])
        (target / name).write_text(text.replace('id: root', 'id: root\n' + extra, 1))
