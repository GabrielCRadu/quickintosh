local layout = dofile('modules/hyprland-lua/keyboard-layout.lua')
local path = os.tmpname()
local function with(text)
    local file = assert(io.open(path, 'w')); file:write(text); file:close()
    local found = layout({ path .. '.missing', path })
    return found.layout .. '|' .. found.variant .. '|' .. found.options
end
local function is(text, expected) local got = with(text); assert(got == expected, got .. ' instead of ' .. expected) end

-- A plain US keyboard types a double quote at once: no variant with dead keys unless someone chose it.
is('', 'us||compose:menu')
is('KEYMAP=us\nXKBLAYOUT=us\nXKBMODEL=pc105+inet\nXKBOPTIONS=terminate:ctrl_alt_bksp\n', 'us||terminate:ctrl_alt_bksp,compose:menu')
is('XKBLAYOUT="us"\nXKBVARIANT="intl"\nXKBOPTIONS=""\n', 'us|intl|compose:menu')
is("# XKBLAYOUT=fr\nXKBLAYOUT='br'\n", 'br||compose:menu')
is('XKBLAYOUT=us,ru\nXKBVARIANT=,phonetic\nXKBOPTIONS=grp:alt_shift_toggle,compose:ralt\n', 'us,ru|,phonetic|grp:alt_shift_toggle,compose:ralt')
is('Section "InputClass"\n        Option "XkbLayout" "de"\n        Option "XkbVariant" "nodeadkeys"\nEndSection\n', 'de|nodeadkeys|compose:menu')
is('XKBLAYOUT=us"; os.exit()\n', 'us||compose:menu')
os.remove(path)
assert(layout({ path }).layout == 'us', 'without any file')

local file = assert(io.open('modules/hyprland-lua/hyprland.lua')); local config = file:read('*a'); file:close()
assert(config:find('/.config/hypr/keyboard-layout.lua', 1, true) and not config:find('"intl"', 1, true))
print('PASS keyboard layout of the system')
