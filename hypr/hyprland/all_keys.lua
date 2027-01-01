-- SPDX-License-Identifier: GPL-3.0-or-later
-- Who has the keys: a window that took all shortcuts, or was given them, and the one key that always leads out of it
-- (shell/profiles/services/allKeys.qml).
-- New: looked at Hyprland, which tells nobody that a window asked (src/protocols/ShortcutsInhibit.cpp): it then runs only
-- binds with dont_inhibit, so the same key is bound without and with it, and only the second one hears a taken key.

local events  = require("utils.events")
local json    = require("utils.json")
local keymap  = require("hyprland.keymap")
local windows = require("utils.windows")

local M = { LEAD_OUT = "Windows|Shortcuts of this computer in a window that has all keys, and back" }

local GIVEN   = "muda-all-keys"
local LED_OUT = "muda-keys-led-out"

local free = false
local said = {}

local function say(win, state)
    events.tell("allkeys", json.encode({
        screen = win.monitor and win.monitor.name or "",
        state  = state,
        key    = keymap.key_of(M.LEAD_OUT),
    }))
end

local function follow(active)
    keymap.rest(active ~= nil and windows.has_tag(active, GIVEN))
end

local function lead_out(win, on)
    windows.tag(win, LED_OUT, on)
    hl.dispatch(hl.dsp.window.set_prop({ prop = "no_shortcuts_inhibit", value = on and "true" or "unset", window = win }))
end

function M.is_given(win)
    return windows.has_tag(win, GIVEN)
end

function M.give(target, on)
    local win = windows.find(target)
    if not win then return end
    if on and windows.has_tag(win, LED_OUT) then lead_out(win, false) end
    windows.tag(win, GIVEN, on)
    follow(hl.get_active_window())
    said[windows.key(win)] = on or nil
    say(win, on and "taken" or "back")
end

function M.nobody_took_it()
    free = true
end

local function was_taken()
    local taken = not free
    free = false
    return taken
end

function M.lead_out_or_back()
    local taken, win = was_taken(), hl.get_active_window()
    if not win then return end
    if M.is_given(win) then
        M.give(win, false)
    elseif windows.has_tag(win, LED_OUT) then
        lead_out(win, false)
        say(win, "taken")
    elseif taken then
        lead_out(win, true)
        say(win, "ledout")
    end
end

local function say_once()
    local taken, win = was_taken(), hl.get_active_window()
    if taken and win and not said[windows.key(win)] then
        said[windows.key(win)] = true
        say(win, "taken")
    end
end

for _, key in ipairs({ "SUPER + SUPER_L", "SUPER + SUPER_R" }) do
    for _, hears in ipairs({ { act = M.nobody_took_it }, { act = say_once, always = true } }) do
        hl.bind(key, hears.act, { non_consuming = true, ignore_mods = true, dont_inhibit = hears.always, description = "muda: who has the keys" })
    end
end

hl.on("window.active", follow)
hl.on("window.close", function(win)
    local closed, active = windows.key(win), hl.get_active_window()
    if closed then said[closed] = nil end
    follow(windows.key(active) ~= closed and active or nil)
end)
follow(hl.get_active_window())

return M
