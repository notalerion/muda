-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- The keyboard goes to the window that is clicked or that opens, also when a layer (desktop, note, panel) had it.
-- Hyprland 0.57 keeps the last window as the focused one while a layer has the keyboard. A click in that window
-- therefore moves nothing (InputManager.cpp, processMouseDownNormal), a window that opens gets none (Window.cpp,
-- "check LS focus grab"), and a panel that closes gives it back only to a window of its own screen, after the event.
-- A layer under the pointer gets it back as long as it asks: so the desktop and the notes stop asking once they lose it.
-- New: looked at input:follow_mouse, mouse_refocus and layers_hog_keyboard_focus; none is about the click.

local minimize = require("hyprland.minimize")

local BACKGROUND, BOTTOM, TOP, OVERLAY = 0, 1, 2, 3
local AFTER_EVENT = 1

local function may_take_keyboard(from, to)
    for _, layer in ipairs(hl.get_layers()) do
        if layer.mapped and layer.layer >= from and layer.layer <= to and layer.keyboard_interactivity ~= 0 then
            return true
        end
    end
    return false
end

local function give(win)
    if win and win.mapped and not win.hidden and win.workspace and win.workspace.visible then
        hl.dispatch(hl.dsp.focus({ window = win }))
    end
end

local function after_unlock()
    if not may_take_keyboard(TOP, OVERLAY) then
        local workspace = hl.get_active_workspace()
        give(hl.get_active_window() or (workspace and workspace.last_window))
    end
end

for _, button in ipairs({ "mouse:272", "mouse:273" }) do
    hl.bind(button, function()
        if not may_take_keyboard(BACKGROUND, BOTTOM) then
            return
        end
        local win = minimize.window_at_cursor()
        if win and win.active then
            give(win)
        end
    end, { non_consuming = true, transparent = true, ignore_mods = true, description = "muda: a click gives the keyboard" })
end

hl.on("window.open", function(win)
    if win and not win.active and may_take_keyboard(BACKGROUND, BOTTOM) then
        give(win)
    end
end)

hl.on("layer.closed", function(layer)
    local screen = layer and layer.layer >= TOP and layer.monitor
    if not screen or #hl.get_monitors() < 2 then
        return
    end
    local name = screen.name
    hl.timer(function()
        local win = hl.get_active_window()
        if win and win.monitor and win.monitor.name ~= name and not may_take_keyboard(BACKGROUND, OVERLAY) then
            give(win)
        end
    end, { timeout = AFTER_EVENT, type = "oneshot" })
end)

return { after_unlock = after_unlock }
