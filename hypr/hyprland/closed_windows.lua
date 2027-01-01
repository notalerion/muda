-- SPDX-License-Identifier: GPL-3.0-or-later
-- Tells the shell where a window was when it closes (shell/profiles/services/closedWindows.qml).
-- New: looked at reopen.lua, which puts such a window back, and openagain.py, which can only ask while a window is there.

local json     = require("utils.json")
local windows  = require("utils.windows")
local desktops = require("hyprland.desktops")

local SHORT_ENOUGH_FOR_AN_EVENT = 100

local function area(win)
    return win.size.x * win.size.y
end

local function belongs_to_another(win)
    if not win.floating then return false end
    for _, other in ipairs(hl.get_windows() or {}) do
        if other.address ~= win.address and other.pid == win.pid and other.mapped ~= false and area(win) * 2 < area(other) then
            return true
        end
    end
    return false
end

local function number_of(workspace, mon)
    if not workspace or workspace.special then return nil end
    for number, id in ipairs(desktops.list(mon)) do
        if id == workspace.id then return number end
    end
end

local function place_of(win)
    local mon = win.monitor
    local screen = mon and windows.screen(mon)
    if not screen or belongs_to_another(win) then return {} end
    return {
        pid      = win.pid,
        class    = win.initial_class ~= "" and win.initial_class or win.class,
        ending   = (win.title or ""):sub(-SHORT_ENOUGH_FOR_AN_EVENT),
        screen   = mon.description ~= "" and mon.description or mon.name,
        output   = mon.name,
        screenW  = screen.w,
        screenH  = screen.h,
        desktop  = number_of(win.workspace, mon),
        x        = win.at.x - screen.x,
        y        = win.at.y - screen.y,
        w        = win.size.x,
        h        = win.size.y,
        floating = win.floating == true,
        full     = windows.fullscreen(win),
    }
end

hl.on("window.close", function(win)
    local key = windows.key(win)
    if not key then return end
    local told = place_of(win)
    told.address = key:sub(3)
    hl.dispatch(hl.dsp.event("muda-closed>>" .. json.encode(told)))
end)
