"""Connect an existing Rice Manager session to Quickintosh's opacity policy."""
from pathlib import Path
import shutil

LEGACY = 'hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/hypr-toggle-blur")'
ACTION = ('(RICE_MANAGER_PROFILE == "quickintosh" and function() '
          'pcall(INFINITE_OPACITY.toggle) end or ' + LEGACY + ')')
RULES = 'pcall(require, "config.noblur")'
SCOPED = 'if RICE_MANAGER_PROFILE ~= "quickintosh" then ' + RULES + ' end'


def install(home):
    common = home / '.config/rice-manager/common'
    config = common / 'hyprland.lua'
    if not config.exists():
        return False
    if 'INFINITE_OPACITY = {' not in (common / 'quickintosh-visuals.lua').read_text():
        raise ValueError("Missing Quickintosh opacity policy")
    edits = {}
    for path, old, new in [(common / 'binds.lua', LEGACY, ACTION), (config, RULES, SCOPED)]:
        text = path.read_text()
        if new in text:
            continue
        if text.count(old) != 1:
            raise ValueError(f"Unrecognized opacity configuration in {path}")
        edits[path] = text.replace(old, new)

    # Import once. Personal Hyprland profiles continue using their own list.
    previous = home / '.config/hypr/noblur-apps.txt'
    state = home / '.local/state/infinite-desktop/opaque-classes'
    if previous.exists() and not state.exists():
        state.parent.mkdir(parents=True, exist_ok=True)
        with state.open('x') as output:
            output.write(previous.read_text())
    for path, text in edits.items():
        backup = path.with_suffix('.lua.before-opacity-shortcut')
        if not backup.exists():
            shutil.copy2(path, backup)
        path.write_text(text)
    return True


if __name__ == '__main__':
    print('Managed shortcut installed' if install(Path.home()) else 'Using bundled shortcut')
