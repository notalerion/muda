-- SPDX-License-Identifier: GPL-3.0-or-later
-- Right click on the taskbar: cascade the windows, or show them side by side or stacked, and undo it.
-- The windows of the desktop shown on one screen; minimized, pinned and other desktops stay as they are.
local windows = require("utils.windows")
local snap = require("hyprland.snap")
local M = {}

local STEP = 32 -- how far each window of a cascade is from the one before
local before = {} -- { address, floating, rect } from before the last call

local function by_address(address)
    return hl.get_window("address:" .. address)
end

local function windows_on(mon)
    local ws = mon.active_workspace
    local out = {}
    for _, win in ipairs(hl.get_windows() or {}) do
        if win.mapped ~= false and not win.pinned and win.workspace and ws and win.workspace.id == ws.id then
            out[#out + 1] = win
        end
    end
    -- The one used last comes first
    table.sort(out, function(a, b) return (a.focus_history_id or 0) < (b.focus_history_id or 0) end)
    return out
end

local function start(name)
    local mon = hl.get_monitor(name)
    local wins = mon and windows_on(mon) or {}
    if #wins == 0 then
        return nil
    end
    before = {}
    for _, win in ipairs(wins) do
        if windows.fullscreen(win) ~= 0 then
            snap.restore(win)
        end
        local now = by_address(win.address) or win
        before[#before + 1] = {
            address = now.address, floating = now.floating, rect = windows.rect_of(now),
        }
        if not now.floating then
            windows.float(now, true)
        end
    end
    return wins, mon
end

function M.cascade(name)
    local wins, mon = start(name)
    if not wins then
        return
    end
    local area = snap.usable_area(mon, 8, snap.titlebar_inset_for(wins[1]))
    local w, h = area.w * 0.6, area.h * 0.65
    -- Starts again at the corner when the next one would leave the screen
    local fit = math.max(1, math.floor(math.min(area.w - w, area.h - h) / STEP) + 1)
    for i = #wins, 1, -1 do
        local n = (#wins - i) % fit
        windows.put(wins[i], windows.rect(area.x + n * STEP, area.y + n * STEP, w, h))
        hl.dispatch(hl.dsp.focus({ window = wins[i] }))
        windows.lay(wins[i], "top")
    end
end

local function grid(name, across)
    local wins, mon = start(name)
    if not wins then
        return
    end
    local lines = #wins <= 3 and 1 or math.floor(math.sqrt(#wins))
    local at = 0
    for line = 0, lines - 1 do
        local count = math.floor(#wins / lines) + (line < #wins % lines and 1 or 0)
        for n = 0, count - 1 do
            at = at + 1
            local win = wins[at]
            local bar = snap.titlebar_inset_for(win)
            local area = snap.usable_area(mon, 0, 0)
            local cols, rows, col, row = count, lines, n, line
            if not across then
                cols, rows, col, row = lines, count, line, n
            end
            local cw, ch = area.w / cols, area.h / rows
            windows.put(win, windows.rect(area.x + col * cw + 4, area.y + row * ch + 4 + bar, cw - 8, ch - 8 - bar))
        end
    end
end

function M.side_by_side(name) grid(name, true) end

function M.stacked(name) grid(name, false) end

function M.undo()
    for _, old in ipairs(before) do
        local win = by_address(old.address)
        if win and old.floating then
            windows.put(win, old.rect)
        elseif win then
            windows.float(win, false)
        end
    end
    before = {}
end

return M
