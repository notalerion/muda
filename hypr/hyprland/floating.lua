-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Loose windows as in Windows: where a new one stands, the last place of each program, and Super+D.
-- From: Mouse-First (src/lua/mousefirst.lua, src/js/geometry.js, MIT) for the float rule and the fitting,
-- OmaFloat (profile/desktop.py, MIT) for Super+D.

local files   = require("utils.files")
local windows = require("utils.windows")
local snap    = require("hyprland.snap")
local zones = require("hyprland.zones")

local M = {}

local AWAY              = "special:muda-desktop"
local FLOATED_BY_US     = "muda-profile-floated"
local GAME              = "game"
local FLOATS_BY_ITSELF  = { "float", "float_50_60", "float_60_70", "float_70_80" } -- rules.lua
local CASCADE_STEP      = 28
local CASCADE_MOST      = 12
local SAME_PLACE        = 8
local OVERSIZE_RATIO    = 0.90
local VERSION           = 1
local WRITE_AFTER       = 1000
local LOOK_EVERY        = 100
local LOOKS             = 20
local SAME_MIDDLE       = 2

local state = {
    enabled       = false,
    subscriptions = {},
    float_rule    = nil,
    positions     = {},  -- program -> { x_rel, y_rel, w, h, monitor }
    newer_file    = false,
    just_placed   = {},  -- window -> { x, y }
    session       = nil, -- { parked, left, snapped }
}

local function positions_path()
    return MUDA_FLOATING_STATE or files.lasting("window-positions.json")
end

local function session_path()
    return MUDA_DESKTOP_STATE or files.session("muda-desktop.json")
end

local function program(win)
    local class = win.initial_class or win.class
    return class and class ~= "" and class:lower() or nil
end

local function same_desktop(a, b)
    return a.workspace and b.workspace and a.workspace.name == b.workspace.name
end

local function screen_and_area(win)
    local mon = win.monitor or hl.get_active_monitor()
    local screen = mon and windows.screen(mon)
    return screen, screen and snap.usable_area(screen, 0, snap.titlebar_inset_for(win))
end

local function is_place(p)
    return type(p) == "table" and type(p.x_rel) == "number" and type(p.y_rel) == "number"
        and type(p.w) == "number" and type(p.h) == "number" and p.w > 0 and p.h > 0
end

local function load_positions()
    local read = files.read(positions_path())
    state.newer_file = read.version ~= nil and read.version ~= VERSION
    for name, place in pairs(read.version == VERSION and type(read.positions) == "table" and read.positions or {}) do
        if is_place(place) then
            state.positions[name] = place
        end
    end
end

-- A window that closes fades in that moment, and the disk may let the compositor wait
local writing = require("utils.countdown")()

local function write_positions()
    if not state.newer_file then
        files.write(positions_path(), { version = VERSION, positions = state.positions })
    end
end

local function session()
    if not state.session then
        local read = files.read(session_path())
        read = read.version == VERSION and read or {}
        local parked = {}
        for _, item in ipairs(read.parked or {}) do
            parked[item.key] = item
        end
        state.session = { parked = parked, left = read.left or {}, snapped = read.snapped or {} }
    end
    return state.session
end

local function write_session()
    local now, parked = session(), {}
    for _, item in pairs(now.parked) do
        parked[#parked + 1] = item
    end
    files.write(session_path(), { version = VERSION, parked = parked, left = now.left, snapped = snap.entries() })
end

function M.fit_single_screen(r, area)
    if r.w > area.w or r.h > area.h then
        local w = math.min(r.w, area.w * OVERSIZE_RATIO)
        local h = math.min(r.h, area.h * OVERSIZE_RATIO)
        return windows.centred(windows.round(w), windows.round(h), area)
    end
    return windows.into(r, area)
end

local function is_inside(r, area)
    return r.x >= area.x and r.y >= area.y and r.x + r.w <= area.x + area.w and r.y + r.h <= area.y + area.h
end

local function is_larger(r, area)
    return r.w > area.w or r.h > area.h
end

function M.grew_back(put, now)
    return (now.w > put.w or now.h > put.h)
        and math.abs(now.x + now.w / 2 - put.x - put.w / 2) <= SAME_MIDDLE
        and math.abs(now.y + now.h / 2 - put.y - put.h / 2) <= SAME_MIDDLE
end

-- Hyprland gives a program its smallest size back at its next picture, around the middle and without an event:
-- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/desktop/view/window/Window.cpp#L1791
local function keep_title_in_sight(win, put, when_grown)
    local key, looks, look = windows.key(win), 0, nil
    local function look_soon() hl.timer(look, { timeout = LOOK_EVERY, type = "oneshot" }) end
    look = function()
        looks = looks + 1
        local there = windows.find(key)
        local now = there and there.mapped ~= false and windows.rect_of(there)
        if now and looks < LOOKS and windows.near(now, put, 1) then
            return look_soon()
        end
        if not now or not there.floating or windows.fullscreen(there) ~= 0 or snap.is_managed(there) or not M.grew_back(put, now) then
            return
        end
        local _, area = screen_and_area(there)
        if area and not is_inside(now, area) then
            now = windows.into(now, area)
            windows.move(there, now.x, now.y)
        end
        if when_grown then when_grown(now) end
    end
    look_soon()
end

function M.put_in_room(win, now, r, when_grown)
    windows.put(win, r)
    if r.w < now.w or r.h < now.h then
        keep_title_in_sight(win, r, when_grown)
    end
end

function M.toggle()
    hl.dispatch(hl.dsp.window.float())
    local win = hl.get_active_window()
    if not win or not win.floating or windows.fullscreen(win) ~= 0 then
        return
    end
    local _, area = screen_and_area(win)
    local now = windows.rect_of(win)
    if area and not is_inside(now, area) then
        M.put_in_room(win, now, M.fit_single_screen(now, area))
    end
end

local function has_no_place_yet(r, area)
    return math.abs(r.x) <= 2 and math.abs(r.y) <= 2 or math.abs(r.x - area.x) <= 2 and math.abs(r.y - area.y) <= 2
end

local function is_beside(a, b)
    return a ~= nil and math.abs(a.x - b.x) <= SAME_PLACE and math.abs(a.y - b.y) <= SAME_PLACE
end

local function covers_another(win, r)
    local key = windows.key(win)
    for _, other in ipairs(program(win) and hl.get_windows() or {}) do
        local other_key = windows.key(other)
        if other_key ~= key and program(other) and other.mapped ~= false and other.floating and same_desktop(other, win)
            and (is_beside(other.at, r) or is_beside(state.just_placed[other_key], r)) then
            return true
        end
    end
    return false
end

local function cascaded(win, r, area)
    for _ = 1, CASCADE_MOST do
        if not covers_another(win, r) then
            break
        end
        local x, y = r.x + CASCADE_STEP, r.y + CASCADE_STEP
        r = M.fit_single_screen({
            x = x + r.w > area.x + area.w and area.x + CASCADE_STEP or x,
            y = y + r.h > area.y + area.h and area.y + CASCADE_STEP or y,
            w = r.w,
            h = r.h,
        }, area)
    end
    return r
end

local function first_place(win, now, area, was_tiled)
    local saved = state.positions[program(win)]
    if saved then
        return M.fit_single_screen({ x = area.x + saved.x_rel, y = area.y + saved.y_rel, w = saved.w, h = saved.h }, area)
    elseif was_tiled then
        local size = zones.default_size(area)
        return windows.centred(size.w, size.h, area)
    elseif is_inside(now, area) and not has_no_place_yet(now, area) then
        return now
    end
    local w = now.w > area.w and area.w * OVERSIZE_RATIO or now.w
    local h = now.h > area.h and area.h * OVERSIZE_RATIO or now.h
    return windows.centred(windows.round(w), windows.round(h), area)
end

local function remember_position(win, r)
    if not state.enabled or not win.floating or windows.fullscreen(win) ~= 0 or snap.is_managed(win) then
        return
    end
    local name, screen, area = program(win), screen_and_area(win)
    if not name or not area then
        return
    end
    r = r or windows.rect_of(win)
    state.just_placed[windows.key(win)] = nil
    state.positions[name] = { x_rel = r.x - area.x, y_rel = r.y - area.y, w = r.w, h = r.h, monitor = screen.name }
    writing.start_once(WRITE_AFTER, write_positions)
end

local function mark_as_floated(win)
    for _, tag in ipairs(FLOATS_BY_ITSELF) do
        if windows.has_tag(win, tag) then
            return
        end
    end
    windows.tag(win, FLOATED_BY_US, true)
end

local function covers_screen(r, screen)
    return r.w >= screen.w and r.h >= screen.h
end

local function is_x11_menu_or_whole_screen(win, now, screen)
    return windows.has_tag(win, "xwl_popup") or win.xwayland and covers_screen(now, screen)
end

local function bring_into_room(win)
    local screen, area = screen_and_area(win)
    local now = windows.rect_of(win)
    if not win.floating or not area or not is_larger(now, area) or windows.has_tag(win, GAME) or is_x11_menu_or_whole_screen(win, now, screen) then
        return false
    end
    M.put_in_room(win, now, M.fit_single_screen(now, area))
    return true
end

--- A window that opened, on the screen that displays.lua chose: where its program stood last, else where it
--- put itself, else in the middle; never exactly on another one of its program
function M.place_new_window(win, was_tiled)
    if not win or win.mapped == false or win.pinned or windows.fullscreen(win) ~= 0
        or windows.is_special(win) then
        return false
    end
    if not state.enabled then
        return bring_into_room(win)
    end
    mark_as_floated(win)
    local _, area = screen_and_area(win)
    if not area then
        return false
    end
    local now = windows.rect_of(win)
    if not win.floating then
        windows.float(win, true)
    end
    if windows.has_tag(win, GAME) and is_larger(now, area) then
        return true
    end
    local r = cascaded(win, first_place(win, now, area, was_tiled), area)
    state.just_placed[windows.key(win)] = r
    if not windows.near(r, now, 1) then
        M.put_in_room(win, now, r)
    end
    return true
end

--- The upper or the lower edge of a window that is taller than the free room
function M.show_edge(direction)
    local win = hl.get_active_window()
    if not win or not win.floating or windows.fullscreen(win) ~= 0 or snap.is_managed(win) then
        return
    end
    local _, area = screen_and_area(win)
    local r = windows.rect_of(win)
    if area and r.h > area.h then
        windows.move(win, r.x, direction == "up" and area.y or area.y + area.h - r.h)
    end
end

-- ── Super+D ───────────────────────────────────────────────────

local function is_away(win)
    return win ~= nil and win.workspace ~= nil and win.workspace.name == AWAY
end

local function windows_away()
    local out = {}
    for _, win in ipairs(hl.get_windows()) do
        if is_away(win) then
            out[#out + 1] = win
        end
    end
    return out
end

function M.is_desktop_shown()
    return #windows_away() > 0
end

local function bring_back(win, from)
    local to = require("hyprland.desktops").resolve(from.workspace)
    if not to then
        local mon = from.monitor and hl.get_monitor(from.monitor) or hl.get_active_monitor()
        to = mon and mon.active_workspace and mon.active_workspace.addressable_name or 1
    end
    windows.to_workspace(win, to, false)
end

function M.restore_desktop()
    local away, parked = windows_away(), session().parked
    if #away == 0 then
        return false
    end
    local last_used
    for _, win in ipairs(away) do
        local from = parked[windows.key(win)] or {}
        bring_back(win, from)
        last_used = from.was_active and win or last_used
    end
    session().parked = {}
    write_session()
    if last_used then
        windows.focus(last_used)
    end
    return true
end

--- One window comes back while the desktop is shown, the others stay away
function M.unpark(win)
    if not is_away(win) then
        return false
    end
    local parked, key = session().parked, windows.key(win)
    bring_back(win, parked[key] or {})
    parked[key] = nil
    write_session()
    return true
end

--- All windows in sight go away. With none in sight those that went come back
function M.show_desktop()
    local seen = windows.in_sight()
    if #seen == 0 then
        return M.restore_desktop()
    end
    local in_use, before, parked = windows.key(hl.get_active_window()), session().parked, {}
    for _, win in ipairs(windows_away()) do
        local key = windows.key(win)
        local item = before[key] or { key = key }
        item.was_active = item.was_active and not in_use
        parked[key] = item
    end
    for _, win in ipairs(seen) do
        local key = windows.key(win)
        parked[key] = {
            key        = key,
            workspace  = win.workspace.addressable_name,
            monitor    = win.monitor and win.monitor.name,
            was_active = key == in_use,
        }
        windows.to_workspace(win, AWAY, false)
    end
    session().parked = parked
    write_session()
    return true
end

-- ── Another style and back ────────────────────────────────────

function M.place_of(win)
    local screen = win.monitor and windows.screen(win.monitor)
    local r = screen and snap.restore_geometry_for(win)
    if not r then
        return nil
    end
    local entry = snap.get_entry(win) or {}
    local snapped = entry.mode == "snapped"
    return {
        x            = r.x - screen.x,
        y            = r.y - screen.y,
        w            = r.w,
        h            = r.h,
        zone         = entry.zone or snap.is_maximized(win) and "maximize" or nil,
        from_snapped = entry.from_snapped,
        target       = snapped and entry.target or nil,
        area         = snapped and entry.area or nil,
    }
end

function M.stand_inside(win, mon, place)
    local screen = windows.screen(mon)
    local area = snap.usable_area(screen, 0, snap.titlebar_inset_for(win))
    windows.put(win, M.fit_single_screen(windows.rect(screen.x + place.x, screen.y + place.y, place.w, place.h), area))
end

function M.keep_places()
    M.restore_desktop()
    local left = {}
    for _, win in ipairs(hl.get_windows()) do
        local ours = win.floating and not win.pinned and (windows.has_tag(win, FLOATED_BY_US) or snap.is_managed(win))
        left[windows.key(win)] = ours and M.place_of(win) or nil
    end
    session().left = left
end

function M.put_back(win, was)
    local screen = win.monitor and windows.screen(win.monitor)
    if not screen then
        return
    end
    local bar = snap.titlebar_inset_for(win)
    local free = windows.rect(screen.x + was.x, screen.y + was.y, was.w, was.h)
    if not snap.may_stay(free, bar, screen) then
        free = M.fit_single_screen(free, snap.usable_area(screen, 0, bar))
    end
    snap.put_back(win, free, was)
end

function M.settle()
    local left = session().left
    for _, win in ipairs(hl.get_windows()) do
        local was = win.mapped ~= false and left[windows.key(win)]
        if was then
            mark_as_floated(win)
            M.put_back(win, was)
        elseif not win.floating and not windows.has_tag(win, FLOATED_BY_US) then
            snap.unmaximize(win)
            M.place_new_window(win, true)
        end
    end
    local in_use = hl.get_active_window()
    if in_use and in_use.floating then
        windows.lay(in_use, "top")
    end
    session().left = {}
    write_session()
end

local function is_dialog_of(win, other)
    return other.pid == win.pid and other.size.x * other.size.y * 2 < win.size.x * win.size.y
end

-- Hyprland draws loose windows over a maximised one even when it lies on top, and the clicks then go to
-- the one below the picture
local function lay_others_behind(win)
    local all = hl.get_windows()
    for i = #all, 1, -1 do
        local other = all[i]
        if other.address ~= win.address and other.floating and not other.pinned and same_desktop(other, win) then
            windows.lay(other, is_dialog_of(win, other) and "top" or "bottom")
        end
    end
end

local function raise_window_in_use(win, reason)
    if not win or not win.floating or reason == windows.POINTER_PASSED_BY then
        return
    end
    windows.lay(win, "top")
    if windows.fullscreen(win) ~= 0 then
        lay_others_behind(win)
    end
end

function M.enable()
    writing.now()
    load_positions()
    if state.enabled then
        return
    end
    state.enabled = true
    snap.take_entries(session().snapped)
    session().snapped = {}
    snap.set_free_move_hook(remember_position)
    if state.float_rule then
        state.float_rule:set_enabled(true)
    else
        state.float_rule = hl.window_rule({ name = "muda-profile-windows-float", match = { class = ".*" }, float = true })
    end
    state.subscriptions = {
        hl.on("window.active", raise_window_in_use),
        hl.on("window.close", function(win)
            remember_position(win)
            state.just_placed[windows.key(win)] = nil
        end),
        hl.on("config.unload", function()
            writing.now()
            write_session()
        end),
    }
end

function M.disable()
    M.restore_desktop()
    state.enabled = false
    snap.set_free_move_hook(nil)
    if state.float_rule then
        state.float_rule:set_enabled(false)
    end
    for _, win in ipairs(hl.get_windows()) do
        if windows.has_tag(win, FLOATED_BY_US) then
            windows.tag(win, FLOATED_BY_US, false)
            if win.mapped ~= false and win.floating and not win.pinned then
                snap.unmaximize(win)
                windows.float(win, false)
            end
        end
    end
    state.just_placed = {}
    write_session()
    for _, subscription in ipairs(state.subscriptions) do
        subscription:remove()
    end
    state.subscriptions = {}
end

return M
