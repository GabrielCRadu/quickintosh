"""Provide deterministic audio, power, usage and timer data only to the private copy."""
from pathlib import Path
import re


def prepare(source, app, fixture_directory):
    _, services = fixture_directory(source, app, ('services', 'ResourcesState.qml'))
    (services / 'PomodoroState.qml').unlink()
    for real, fake in [('ResourcesState', 'MeterResources'), ('PomodoroState', 'MeterFocus')]:
        (services / (real + '.qml')).write_bytes(Path(__file__).with_name(fake + '.qml').read_bytes())
    origin, target = fixture_directory(source, app, ('ui', 'widgets', 'types', 'VolumeWidget.qml'))
    (target / 'BatteryWidget.qml').unlink()
    for name in ('VolumeWidget.qml', 'BatteryWidget.qml'):
        content = (origin / name).read_text().replace('UPower.', 'ResourcesState.')
        content = content.replace('Pipewire.defaultAudioSink', 'ResourcesState.output')
        content = re.sub(r'PwObjectTracker\s*\{[^}]*\}', '', content)
        (target / name).write_text(content)
