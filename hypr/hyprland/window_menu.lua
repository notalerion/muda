-- Asks the shell for the menu of a window (right click on its title bar). Without a shell, or
-- with a style that has no such menu, nothing listens and nothing happens.
local all_keys = require("hyprland.all_keys")

local M = {}

-- "window.menu ADDRESS,X,Y,MAXIMIZED,HAS_ALL_KEYS" with the pointer in layout coordinates
function M.open(address, at)
    if type(address) ~= "string" or not address:match("^0x%x+$") then
        return false
    end
    local win = hl.get_window("address:" .. address)
    local pos = at or hl.get_cursor_pos()
    if not win or not pos then
        return false
    end
    hl.dispatch(hl.dsp.event(string.format("muda-shell>>event>>window.menu %s,%d,%d,%d,%d",
        address, math.floor(pos.x), math.floor(pos.y), tonumber(win.fullscreen) == 1 and 1 or 0, all_keys.is_given(win) and 1 or 0)))
    return true
end

--- Alt + Space: at the corner of the active window
function M.open_active()
    local win = hl.get_active_window()
    return win ~= nil and M.open(win.address, { x = win.at.x, y = win.at.y })
end

return M
