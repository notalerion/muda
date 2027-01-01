-- SPDX-License-Identifier: GPL-3.0-or-later
-- While one types, a window that comes or asks by itself gets no keys: it waits, tagged, and its button in the bar says so
-- (shell/profiles/services/wm.qml). Enter, Tab, Escape, a key that starts something, a shortcut, a click and a panel that closes ask for something: what comes after them gets the keys.
-- Of a key only the moment is kept, and the window it went to.
-- "window.open_early" comes before a new window gets the keys, "window.urgent" before focus_on_activate is read:
-- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/desktop/view/window/Window.cpp#L825
-- New: looked at misc:focus_on_activate and the rule no_initial_focus, which know nothing of typing, and at the focus
-- stealing prevention of KWin, which compares the same two moments.

local events  = require("utils.events")
local windows = require("utils.windows")
local keys    = require("utils.writing_keys")

local M = {}

local PAUSE_S = 2
local PRESSED = 1
local WAITS   = "muda-waits"

local typed_at, typed_in = nil, nil

local function stop()
    typed_at, typed_in = nil, nil
end

local function makes_a_shortcut()
    for code in pairs(keys.MAKES_A_SHORTCUT) do
        if hl.is_key_down(code) then return true end
    end
    return false
end

local function on_key(code, _, state)
    if state ~= PRESSED then return end
    if keys.ASKS[code] or keys.MAKES_A_SHORTCUT[code] then return stop() end
    if not keys.WRITES[code] then return end
    if makes_a_shortcut() then return stop() end
    typed_at, typed_in = os.time(), hl.get_active_window()
end

local function is_typing()
    local since = typed_at and os.time() - typed_at
    return since ~= nil and since >= 0 and since <= PAUSE_S
end

local function has_to_wait(win)
    if not is_typing() then return false end
    if not typed_in then return true end
    return typed_in.mapped and windows.key(win) ~= windows.key(typed_in) and win.pid ~= typed_in.pid
end

local function desktop_of(win)
    return win and win.workspace and win.workspace.id
end

local function undo_change_of_desktop()
    if typed_in and typed_in.mapped and desktop_of(typed_in) ~= desktop_of(hl.get_active_window()) then
        windows.focus(typed_in)
    end
end

local function set(win, prop, value)
    hl.dispatch(hl.dsp.window.set_prop({ prop = prop, value = value, window = win }))
end

function M.waits(win)
    return win ~= nil and windows.has_tag(win, WAITS)
end

hl.on("input.keyboard.key", on_key)

events.overhear(events.CLICKS, stop, "a click ends the typing")

hl.on("layer.closed", function(layer)
    if layer and layer.keyboard_interactivity ~= 0 then stop() end
end)

hl.on("window.open_early", function(win)
    if not win or not has_to_wait(win) then return end
    set(win, "no_focus", "1")
    set(win, "no_follow_mouse", "1")
    windows.tag(win, WAITS, true)
end)

hl.on("window.open", function(win)
    if not M.waits(win) then return end
    set(win, "no_focus", "unset")
    undo_change_of_desktop()
end)

hl.on("window.urgent", function(win)
    if not win then return end
    local waits = has_to_wait(win)
    set(win, "focus_on_activate", waits and "0" or "unset")
    if waits then windows.tag(win, WAITS, true) end
end)

hl.on("window.active", function(win)
    if not M.waits(win) then return end
    set(win, "no_follow_mouse", "unset")
    windows.tag(win, WAITS, false)
end)

return M
