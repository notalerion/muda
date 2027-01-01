-- SPDX-License-Identifier: GPL-3.0-or-later
-- The windows of the other screens come to the desktop in sight, and go back within a minute.
-- New: looked at window_to_screen in desktops.lua (one window, its place not looked after) and arrange.lua (undo on one screen)

local desktops = require("hyprland.desktops")
local floating = require("hyprland.floating")
local snap     = require("hyprland.snap")
local windows  = require("utils.windows")

local M = {}

local MAY_GO_BACK = 60000

local fetched = {}
local expiry = require("utils.countdown")()

local function tell(can_go_back)
    hl.dispatch(hl.dsp.event("muda-fetched>>" .. (can_go_back and "1" or "0")))
end

local function forget()
    expiry.stop()
    fetched = {}
    tell(false)
end

local function is_known(address)
    for _, was in ipairs(fetched) do
        if was.address == address then return true end
    end
    return false
end

local function some_can_go_back()
    for _, was in ipairs(fetched) do
        if not was.covered then return true end
    end
    return false
end

local function forget_closed(win)
    local address = windows.key(win)
    if not is_known(address) then return end
    for i = #fetched, 1, -1 do
        if fetched[i].address == address then table.remove(fetched, i) end
    end
    if not some_can_go_back() then forget() end
end

local function remember(more)
    for _, was in ipairs(more) do
        if not is_known(was.address) then fetched[#fetched + 1] = was end
    end
    expiry.start(MAY_GO_BACK, forget)
    tell(true)
end

local function in_sight()
    local under_pointer = hl.get_monitor_at_cursor()
    if windows.usable(under_pointer) and under_pointer.dpms_status ~= false then return under_pointer end
    for _, mon in ipairs(windows.monitors()) do
        if mon.dpms_status ~= false then return mon end
    end
end

local function target(name)
    local mon = name and name ~= "" and windows.monitor(name) or in_sight()
    local ws  = mon and mon.active_workspace
    return ws and ws.id > 0 and mon or nil
end

local function is_elsewhere(win, mon)
    return windows.usable(win.monitor) and win.monitor.name ~= mon.name
        and win.workspace ~= nil and not windows.is_special(win)
end

local function set_free(win)
    snap.restore(win)
    windows.leave_fullscreen(win)
end

local function note_and_free(win)
    local was = {
        address  = windows.key(win),
        screen   = win.monitor.name,
        desktop  = win.workspace.id,
        full     = windows.fullscreen(win),
        pinned   = win.pinned,
        floating = win.floating,
        place    = win.floating and floating.place_of(win) or nil,
    }
    set_free(win)
    if was.floating and not was.place then was.place = floating.place_of(win) end
    return was
end

local function bring(win, mon)
    local was = note_and_free(win)
    if was.pinned then windows.pin(win, false) end
    desktops.move_id("address:" .. was.address, mon.active_workspace.id)
    if was.place then floating.stand_inside(win, mon, was.place) end
    if was.pinned then windows.pin(win, true) end
    return was
end

local function send_back(was)
    local win = windows.find(was.address)
    if not win or win.mapped == false or not windows.monitor(was.screen) or windows.is_special(win) then return end
    set_free(win)
    if win.pinned then windows.pin(win, false) end
    desktops.move_id("address:" .. was.address, desktops.resolve(was.desktop))
    if was.place then
        floating.put_back(win, was.place)
    elseif win.floating and not was.floating then
        windows.float(win, false)
    end
    if was.pinned then windows.pin(win, true) end
    if windows.fullscreen(win) ~= was.full then
        hl.dispatch(hl.dsp.window.fullscreen_state({ internal = was.full, client = was.full, window = win }))
    end
end

local function uncover(desktop)
    local out = windows.mapped(function(win)
        return win.workspace and win.workspace.id == desktop.id and windows.fullscreen(win) ~= 0
    end)
    for i, win in ipairs(out) do
        out[i] = note_and_free(win)
        out[i].covered = true
    end
    return out
end

function M.all(name)
    local mon = target(name)
    local coming = mon and windows.last_used_first(function(win) return is_elsewhere(win, mon) end) or {}
    if #coming == 0 then return end
    local covered, moved = uncover(mon.active_workspace), {}
    for i = #coming, 1, -1 do
        moved[#moved + 1] = bring(coming[i], mon)
    end
    remember(table.move(covered, 1, #covered, #moved + 1, moved))
end

function M.one(address, name)
    local win, mon = windows.find(address), target(name)
    if not win or win.mapped == false or not mon or not is_elsewhere(win, mon) then return end
    bring(win, mon)
    windows.focus(win)
end

function M.back()
    local all = fetched
    forget()
    for _, was in ipairs(all) do send_back(was) end
end

function M.press()
    if some_can_go_back() then M.back() else M.all() end
end

hl.on("window.close", forget_closed)

return M
