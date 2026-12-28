"""Exercise the production Lua policy without changing the running compositor."""
from pathlib import Path
import subprocess
import tempfile
import unittest


class WindowOpacity(unittest.TestCase):
    def test_persistence_and_scope(self):
        source = (Path(__file__).resolve().parents[1] /
                  'modules/hyprland-lua/hyprland.lua').read_text()
        policy = source[source.index('local opaqueClassesFile'):source.index('local function readModeFile')]
        with tempfile.TemporaryDirectory() as directory:
            subprocess.run(['lua', '-'], cwd=directory, check=True, input='''
local workspaceStateDir = '.'
local shellActions = {['switcher-next']=true}
local active = 'ardia'
local updates = {}
local hl = {
    get_active_window = function() return {class=active,address='1'} end,
    get_windows = function() return {{class=active,address='1'}, {class=active,address='2'}} end,
    dsp = {window={set_prop=function(v) return v end}},
    dispatch = function(v) updates[v.window] = v.value end,
}
''' + policy + '''
for _, class in ipairs({'ardia','discord-ptb','Discord','com.rtosta.zapzap','org.chromium.Chromium'}) do
    assert(wantsOpaque(class))
end
for _, class in ipairs({'kitty','org.gnome.Nautilus','org.quickintosh.Settings','other'}) do
    assert(not wantsOpaque(class))
end
local function toggle(value)
    local ok, result = pcall(INFINITE_OPACITY.toggle)
    assert(not ok and result:find('INFINITE_OPACITY'))
    refreshState()
    assert((wantsOpaque(active) and 1 or 0) == value)
    assert(updates['address:1'] == value and updates['address:2'] == value)
end
toggle(0)
toggle(1)
active = 'kitty'
toggle(1)
toggle(0)
shellActions = {}
assert(not wantsOpaque('discord'))
''', text=True)

    def test_shortcuts(self):
        source = (Path(__file__).resolve().parents[1] /
                  'modules/hyprland-lua/hyprland.lua').read_text()
        bindings = source[source.index('local function opacityToggle'):source.index('if shellActions["reload"] then', source.index('local function opacityToggle'))]
        subprocess.run(['lua', '-'], check=True, text=True, input='''
local m, keys, count = 'SUPER', {}, 0
local hl = {bind=function(key, callback) keys[key]=callback end}
INFINITE_OPACITY = {toggle=function() count=count+1 end}
''' + bindings + '''
keys["SUPER + SHIFT + B"]()
keys["SUPER + SHIFT + backslash"]()
assert(count == 2)
''')

    def test_managed_profile(self):
        import runpy
        install = runpy.run_path(str(Path(__file__).resolve().parents[1] /
                                     'scripts/install-opacity-shortcut.py'))['install']
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            self.assertFalse(install(home))
            common = home / '.config/rice-manager/common'
            common.mkdir(parents=True)
            config = common / 'hyprland.lua'
            config.write_text('pcall(require, "config.noblur")')
            (common / 'quickintosh-visuals.lua').write_text('INFINITE_OPACITY = {}')
            binds = common / 'binds.lua'
            binds.write_text('hl.bind("SUPER + SHIFT + B", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/hypr-toggle-blur"))')
            previous = home / '.config/hypr/noblur-apps.txt'
            previous.parent.mkdir()
            previous.write_text('example.app\n')
            install(home)
            state = home / '.local/state/infinite-desktop/opaque-classes'
            self.assertEqual(state.read_text(), previous.read_text())
            state.write_text('')
            install(home)
            self.assertEqual(state.read_text(), '')
            for profile in ('quickintosh', 'atual'):
                subprocess.run(['lua', '-'], cwd=common, check=True, text=True, input=f'''
RICE_MANAGER_PROFILE = "{profile}"
local legacy, toggled = false, false
require = function() legacy = true end
INFINITE_OPACITY = {{toggle=function() toggled=true end}}
hl = {{bind=function(key, callback) callback() end,
      dsp={{exec_cmd=function() return function() assert(legacy) end end}}}}
dofile("hyprland.lua")
dofile("binds.lua")
assert(legacy == (RICE_MANAGER_PROFILE == "atual"))
assert(toggled == (RICE_MANAGER_PROFILE == "quickintosh"))
''')


if __name__ == '__main__':
    unittest.main()
