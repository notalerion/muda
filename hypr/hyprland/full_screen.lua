-- SPDX-License-Identifier: GPL-3.0-or-later
-- Full screen that a person gave a window by a key of ours, and the way out of it (shell/profiles/services/fullScreens.qml).
-- One that a program asked for itself never gets the tag.
-- New: looked at tools.lua, which had the bare dispatcher, and snap.lua, which listens to the same event for maximized windows.

local json    = require("utils.json")
local windows = require("utils.windows")
local keymap  = require("hyprland.keymap")

local M = {}

local BY_A_KEY    = "muda-full-screen"
local FULL_SCREEN = 2

local told

local function fills(win)
    return windows.fullscreen(win) >= FULL_SCREEN
end

local function say(topic, text)
    hl.dispatch(hl.dsp.event("muda-" .. topic .. ">>" .. text))
end

local function in_sight(mon, leaving)
    local desktop = mon.active_special_workspace or mon.active_workspace
    local win = desktop and desktop.fullscreen_window
    local ours = win and fills(win) and windows.has_tag(win, BY_A_KEY) and not (leaving and leaving.address == win.address)
    return ours and { screen = mon.name, address = windows.key(win), plays = windows.has_tag(win, "game") } or nil
end

local function tell(leaving)
    local list = {}
    for _, mon in ipairs(windows.monitors()) do
        list[#list + 1] = in_sight(mon, leaving)
    end
    local text = json.encode(list)
    if text ~= told then
        told = text
        say("fullscreens", text)
    end
end

function M.tell_again()
    told = nil
    tell()
end

function M.toggle(target)
    local win = windows.find(target)
    if not win then return end
    local begins = not fills(win)
    windows.tag(win, BY_A_KEY, begins)
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", window = win }))
    if begins and fills(win) then
        tell()
        say("fullscreenbegins", windows.key(win) .. ">>" .. keymap.key_of("Windows|Full screen"))
    end
end

function M.leave(address)
    local win = windows.find(address)
    if win and fills(win) then M.toggle(address) end
end

hl.on("window.fullscreen", function(win)
    if win and not fills(win) and windows.has_tag(win, BY_A_KEY) then
        windows.tag(win, BY_A_KEY, false)
    end
    tell()
end)
hl.on("window.close", tell)
for _, event in ipairs({ "window.move_to_workspace", "workspace.active", "workspace.special_active", "workspace.move_to_monitor", "monitor.added", "monitor.removed" }) do
    hl.on(event, function() tell() end)
end

return M
