-- The keyboard layout the system was set up with (localectl, the installer, the login screen).
-- Settings > Keyboard still has the last word: its choice is applied over this one.
local sources = {
    '/etc/vconsole.conf',                    -- systemd-localed, where it also keeps the X11 layout
    '/etc/default/keyboard',                 -- Debian and Ubuntu
    '/etc/X11/xorg.conf.d/00-keyboard.conf', -- Fedora, and systemd-localed before version 256
}

local function read(path)
    local file = io.open(path, 'r')
    if not file then return nil end
    local text = file:read('*a') or ''
    file:close()
    local found = {}
    for line in text:gmatch('[^\r\n]+') do
        if not line:match('^%s*#') then
            local name, value = line:match('^%s*XKB(%u+)%s*=%s*(.-)%s*$')
            if name then
                value = value:gsub('^(["\'])(.*)%1$', '%2')
            else
                name, value = line:match('^%s*Option%s+"Xkb(%a+)"%s+"([^"]*)"')
            end
            if name then found[name:lower()] = value end
        end
    end
    -- Only what a layout can be named after: this text goes into the configuration.
    for name, value in pairs(found) do
        if value == '' or not value:match('^[%w%-_,:%+%(%)]+$') then found[name] = nil end
    end
    return found.layout and found or nil
end

return function(paths)
    for _, path in ipairs(paths or sources) do
        local found = read(path)
        if found then
            local options = found.options or ''
            -- The Menu key composes accents, unless the system chose another key for it.
            if not options:find('compose:', 1, true) then
                options = options == '' and 'compose:menu' or options .. ',compose:menu'
            end
            return { layout = found.layout, variant = found.variant or '', options = options }
        end
    end
    return { layout = 'us', variant = '', options = 'compose:menu' }
end
