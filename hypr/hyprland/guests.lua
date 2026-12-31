-- SPDX-License-Identifier: GPL-3.0-or-later
-- Windows whose screen was unplugged: they join the desktop in sight and go home, to their desktop and place, when it is back.
-- From: desktops.lua, which had it beside the desktops

local windows = require("utils.windows")

local A_MOVE = 2

return function(desk)

local M = {}

local state   = desk.state
local leaving = {}

local function window(address)
    return hl.get_window("address:" .. address)
end

local function rect_on(win, mon)
    return { x = win.at.x - mon.x, y = win.at.y - mon.y, w = win.size.x, h = win.size.y }
end

local function was_moved(kept, win)
    return kept.rest ~= nil and not windows.near(kept.rest, rect_on(win, win.monitor), A_MOVE)
end

local function is_free(win)
    return win.floating and win.mapped ~= false and win.monitor and windows.fullscreen(win) == 0
        and not (win.workspace and win.workspace.special)
end

function M.desktop_leaves(ws)
    local home = desk.owner_name(ws.id)
    if not ws.monitor or not home or home == ws.monitor.name then return end
    local into = ws.monitor.name == "FALLBACK" and state.places or leaving
    for _, win in ipairs(desk.windows_of(ws.id)) do
        if is_free(win) and not require("hyprland.snap").get_entry(win) then
            local kept = state.places[win.address]
            if not kept then
                into[win.address] = rect_on(win, win.monitor)
                into[win.address].home = home
            elseif was_moved(kept, win) then
                state.places[win.address] = nil
            else
                kept.rest = nil
            end
        end
    end
end

function M.screen_left(name)
    for address, kept in pairs(leaving) do
        if kept.home == name then state.places[address] = kept end
    end
    leaving = {}
end

local function is_settled(kept, win, desktops_are_home)
    local free = win and is_free(win)
    return not win or free and was_moved(kept, win)
        or desktops_are_home and desk.named(kept.home) and not (free and win.monitor.name == kept.home)
end

function M.stand(desktops_are_home)
    local displays, waiting = require("hyprland.displays"), {}
    for address, kept in pairs(state.places) do
        local win = window(address)
        if is_settled(kept, win, desktops_are_home) then
            state.places[address] = nil
        elseif is_free(win) then
            waiting[win] = kept
        end
    end
    displays.gather()
    for win, kept in pairs(waiting) do
        local mon  = win.monitor
        local back = { x = mon.x + kept.x, y = mon.y + kept.y, w = kept.w, h = kept.h }
        if mon.name == kept.home and displays.stands(win, back) then
            windows.put(win, back)
            state.places[win.address] = nil
        else
            kept.rest = rect_on(win, mon)
        end
    end
end

function M.join(ws, into, mon)
    for _, win in ipairs(desk.windows_of(ws.id)) do
        state.homes[win.address] = { id = ws.id, into = into }
        desk.move_window(win, into, mon)
    end
end

function M.send_home()
    for address, guest in pairs(state.homes) do
        local win, home = window(address), desk.owner(guest.id)
        if home and win and win.workspace and win.workspace.id == guest.into then
            desk.move_window(win, guest.id, home)
        end
        if home or not win then state.homes[address] = nil end
    end
end

return M

end
