-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Window minimization for Hyprland using special:minimized.
-- State model (per-window map + LIFO order + persistent recovery/pruning)
-- follows upstream/pieces/inir-MinimizedWindows.qml (GPL-3.0).

local files   = require("utils.files")
local windows = require("utils.windows")

local SPECIAL_WS = "special:minimized"

local state = { order = {}, entries = {} }

local in_transition = false

local function state_path()
    return MUDA_MINIMIZE_STATE or files.session("muda-minimized.json")
end

local function away(win)
    return win ~= nil and win.workspace ~= nil and win.workspace.name == SPECIAL_WS
end

local function selector(ws)
    return ws.addressable_name or (ws.special and ws.name) or (ws.id > 0 and ws.id) or "name:" .. ws.name
end

local function save_state()
    files.write(state_path(), state)
end

local function drop(key)
    state.entries[key] = nil
    for i = #state.order, 1, -1 do
        if state.order[i] == key then
            table.remove(state.order, i)
        end
    end
end

local function remember(key, entry)
    drop(key)
    state.entries[key] = entry
    table.insert(state.order, key)
    save_state()
end

local function forget(key)
    if key and state.entries[key] then
        drop(key)
        save_state()
    end
end

local function load_state()
    local saved, still = files.read(state_path()), {}
    local order, entries = saved.order or {}, saved.entries or {}
    for _, win in ipairs(hl.get_windows()) do
        still[windows.key(win)] = away(win) or nil
    end
    state.order, state.entries = {}, {}
    for _, key in ipairs(order) do
        if still[key] and entries[key] then
            table.insert(state.order, key)
            state.entries[key] = entries[key]
        end
    end
    if #state.order ~= #order then
        save_state()
    end
end

local places = {}

local function set_places(monitor_name, by_window)
    places[monitor_name] = by_window
end

local EDGE = 40
local function middle_of_the_bar(screen)
    local left, top, right, bottom = screen.reserved.left, screen.reserved.top, screen.reserved.right, screen.reserved.bottom
    local most = math.max(left, top, right, bottom)
    local across, down = (screen.w - EDGE) / 2, (screen.h - EDGE) / 2
    if most == bottom then
        return { across, screen.h - EDGE, EDGE, EDGE }
    elseif most == top then
        return { across, 0, EDGE, EDGE }
    elseif most == left then
        return { 0, down, EDGE, EDGE }
    end
    return { screen.w - EDGE, down, EDGE, EDGE }
end

local function screen_of(mon)
    return mon and windows.screen(mon)
end

local function fly(way, win, key)
    local plugin = hl.plugin and hl.plugin.minimize_request
    local screen = plugin and screen_of(win.monitor)
    if not screen then
        return
    end
    local box = (places[screen.name] or {})[key] or middle_of_the_bar(screen)
    plugin[way](key, screen.x + box[1], screen.y + box[2], box[3], box[4])
end

local function in_transit(move)
    in_transition = true
    local ok, err = pcall(move)
    in_transition = false
    if not ok then
        error(err)
    end
end

local function minimize(target)
    local win = windows.find(target)
    local key = windows.key(win)
    if not key or win.mapped == false or away(win) then
        return false
    end

    local screen = screen_of(win.monitor) or {}
    local entry = {
        workspace_addressable = win.workspace and selector(win.workspace),
        monitor               = screen.name,
        monitor_x             = screen.x,
        monitor_y             = screen.y,
        monitor_width         = screen.w,
        monitor_height        = screen.h,
        floating              = win.floating and true or false,
        at                    = win.floating and { x = win.at.x, y = win.at.y } or nil,
        size                  = win.floating and { x = win.size.x, y = win.size.y } or nil,
    }

    fly("leave", win, key)
    in_transit(function() windows.to_workspace(win, SPECIAL_WS, false) end)
    if not away(win) then
        return false
    end
    remember(key, entry)
    return true
end

local function same_screen(entry, screen)
    return entry.monitor == screen.name and entry.monitor_x == screen.x and entry.monitor_y == screen.y
        and entry.monitor_width == screen.w and entry.monitor_height == screen.h
end

local function place_on(entry, screen)
    local r = windows.rect(entry.at.x, entry.at.y, entry.size.x, entry.size.y)
    if not screen or same_screen(entry, screen) then
        return r
    end
    local inset = screen.reserved
    local area = windows.rect(screen.x + inset.left, screen.y + inset.top,
        screen.w - inset.left - inset.right, screen.h - inset.top - inset.bottom)
    return windows.into({
        x = r.x + screen.x - (entry.monitor_x or screen.x),
        y = r.y + screen.y - (entry.monitor_y or screen.y),
        w = math.min(r.w, area.w),
        h = math.min(r.h, area.h),
    }, area)
end

local function restore(target)
    local win = windows.find(target)
    local key = win and windows.key(win) or type(target) == "string" and windows.address(target)
    if not away(win) then
        forget(key)
        return false
    end

    local entry   = state.entries[key] or {}
    local home    = entry.monitor and hl.get_monitor(entry.monitor)
    home          = home and home.enabled ~= false and home or nil
    local mon     = home or hl.get_active_monitor() or windows.monitors()[1]
    local to      = home and require("hyprland.desktops").resolve(entry.workspace_addressable)
        or mon and mon.active_workspace and selector(mon.active_workspace) or 1
    local existed = hl.get_workspace(to) ~= nil

    in_transit(function()
        windows.to_workspace(win, to, false)
        if away(win) then
            return
        end

        local ws = hl.get_workspace(to)
        if home and not existed and ws and not ws.special and (not ws.monitor or ws.monitor.name ~= home.name) then
            hl.dispatch(hl.dsp.workspace.move({ workspace = to, monitor = home.name }))
            ws = hl.get_workspace(to)
        end
        if entry.floating then
            if not win.floating then
                windows.float(win, true)
            end
            windows.put(win, place_on(entry, screen_of(ws and ws.monitor or win.monitor or mon)))
        end
        hl.dispatch(hl.dsp.focus({ window = win }))
        fly("come", win, key)
    end)
    if away(win) then
        return false
    end
    forget(key)
    return true
end

local function restore_last()
    while #state.order > 0 do
        local key = state.order[#state.order]
        if away(windows.find(key)) then
            return restore(key)
        end
        forget(key)
    end
    return false
end

local function in_sight(win, mon)
    local ws, special = win.workspace, mon.active_special_workspace
    if win.mapped == false or win.hidden or win.visible == false or away(win)
        or not ws or not win.monitor or win.monitor.name ~= mon.name then
        return false
    end
    return win.pinned or special and ws.name == special.name
        or mon.active_workspace and ws.id == mon.active_workspace.id or false
end

local function grown(r, by)
    return { x = r.x - by, y = r.y - by, w = r.w + 2 * by, h = r.h + 2 * by }
end

local function rank(win, mon, at, bar, border)
    local body  = windows.rect_of(win)
    local frame = { x = body.x, y = body.y - bar, w = body.w, h = body.h + bar }
    if not windows.contains(grown(frame, border), at.x, at.y) then
        return nil
    end
    local special = mon.active_special_workspace
    local layer   = win.pinned and 3 or win.floating and 2 or 1
    local on_bar  = at.y < body.y and 1 or 0
    local recent  = -(win.focus_history_id or math.huge)
    return {
        special and win.workspace.name == special.name and 1 or 0,
        layer,
        windows.contains(frame, at.x, at.y) and 1 or 0,
        layer == 1 and on_bar or recent,
        layer == 1 and recent or on_bar,
    }
end

local function before(a, b)
    for i, value in ipairs(a) do
        if value ~= b[i] then
            return value > b[i]
        end
    end
    return false
end

local function window_at_cursor(bar_height)
    local at, mon = hl.get_cursor_pos(), hl.get_monitor_at_cursor()
    if not at or not mon then
        return nil
    end
    local border = hl.get_config("general.border_size") or 0
    local best, best_rank
    for _, win in ipairs(hl.get_windows()) do
        local here = in_sight(win, mon) and rank(win, mon, at, bar_height or 0, border)
        if here and (not best or before(here, best_rank)) then
            best, best_rank = win, here
        end
    end
    return best
end

--- Brings a window to the front from wherever it is: minimized, away for the desktop, or behind others
local function show(target)
    local win = windows.find(target)
    if not win then
        return false
    end
    if away(win) then
        return restore(win)
    end
    require("hyprland.floating").unpark(win)
    hl.dispatch(hl.dsp.focus({ window = win }))
    windows.lay(win, "top")
    return true
end

--- A press on the program in the taskbar: the window in use goes, any other comes. Decided here and not in the
--- shell, which hears of a change later than the second of two quick presses
local function press(target)
    local win, active = windows.find(target), hl.get_active_window()
    if win and active and windows.key(active) == windows.key(win) and not (win.workspace and win.workspace.special) then
        return minimize(win)
    end
    return show(win)
end

load_state()

hl.on("window.minimize", function(win, on)
    if win then
        (on and minimize or restore)(win)
    end
end)

local function hidden_room_in_sight(win)
    local name = win and win.workspace and win.workspace.name or nil
    local open = win and win.monitor and win.monitor.active_special_workspace or nil
    local hidden = name == SPECIAL_WS or name == "special:muda-desktop"
    return hidden and open and open.name == name and name or nil
end

local answering = false
local function answer_program_that_asks()
    answering = false
    local win = hl.get_active_window()
    local room = hidden_room_in_sight(win)
    if room then
        hl.dispatch(hl.dsp.workspace.toggle_special((room:gsub("^special:", ""))))
        show(win)
    end
end

hl.on("window.active", function(win)
    local name = win and win.workspace and win.workspace.name or nil
    if not in_transition and not answering and hl.timer and (name == SPECIAL_WS or name == "special:muda-desktop") then
        answering = true
        hl.timer(answer_program_that_asks, { timeout = 1, type = "oneshot" })
    end
end)

hl.on("window.close", function(win) forget(windows.key(win)) end)

hl.on("window.move_to_workspace", function(win, ws)
    if win and not in_transition and ws and ws.name ~= SPECIAL_WS then
        forget(windows.key(win))
    end
end)

return {
    set_places       = set_places,
    minimize         = minimize,
    restore          = function(target)
        if target == nil or target == "" then
            return restore_last()
        end
        return restore(target)
    end,
    restore_last     = restore_last,
    show             = show,
    press            = press,
    is_minimized     = function(target) return away(windows.find(target)) end,
    window_at_cursor = window_at_cursor,
    get_state        = function() return state end,
}
