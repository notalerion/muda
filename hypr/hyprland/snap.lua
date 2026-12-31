-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Snapping as in Windows: fields at the edges while dragging, Super and the arrows, layouts, Snap Assist.
-- Runs only in a style with loose windows (profiles.lua). The fields and the sums are in zones.lua, dragging in drag.lua.
-- From: Mouse-First (src/js/geometry.js, src/lua/mousefirst.lua, MIT) for restoring under the pointer and the binds,
-- hyprtoggle (src/edge_action.cpp, MIT) for the edge between two screens, OmaFloat (profile/profile.lua, MIT)
-- for the room of the title bar.

local files    = require("utils.files")
local windows  = require("utils.windows")
local minimize = require("hyprland.minimize")
local zones    = require("hyprland.zones")
local new_drag = require("hyprland.drag")

local round = windows.round

local M = {}

local SNAPPED          = "muda-snapped"
local REST_MS          = 400
local ALREADY_COVERED  = 0.5
local KEY_PRESSED      = 1

local state = {
    enabled       = false,
    subscriptions = {},
    binds         = false,
    gap           = 4,
    titlebar      = 30,
    chosen        = {},      -- Settings > Multitasking
    entries       = {},      -- window -> { mode, zone, target, area, restore, from_snapped, monitor, workspace }
    last_free     = {},      -- window -> rect
    on_free_move  = nil,
    resting       = nil,     -- { key, shown } while the pointer is on a maximize button
    offer         = nil,     -- { key, zone, rect, mon, others } while the free part shows the other windows
}

local function allows(key)
    return state.chosen[key] ~= false
end

function M.read_options()
    state.chosen = files.read(files.lasting("multitasking.json"))
end

-- ── Places ────────────────────────────────────────────────────

M.monitor_rect = windows.screen

local function title_bars()
    local bars = hl.plugin and hl.plugin.hyprbars
    return bars and bars.has_bar and bars or nil
end

function M.titlebar_inset_for(win)
    local bars = title_bars()
    if not bars then
        return 0
    end
    local known, has = pcall(bars.has_bar, win)
    if known and not has then
        return 0
    end
    return hl.get_config("plugin.hyprbars.bar_height") or state.titlebar
end

function M.usable_area(mon, gap, title_bar)
    local screen = mon.w and mon or windows.screen(mon)
    return screen and zones.area(screen, gap, title_bar)
end

local function area_for(win, screen)
    return M.usable_area(screen, state.gap, M.titlebar_inset_for(win))
end

function M.snap_zone(screen, cursor, screens)
    return zones.at_edge(screen, cursor, screens, allows("snapTop"))
end

function M.may_stay(r, bar, mon)
    return zones.may_stay(r, bar, mon, windows.screens())
end

-- ── What the shell draws ──────────────────────────────────────

local function tell(topic, ...)
    hl.dispatch(hl.dsp.event("muda-snap>>" .. topic .. ">>" .. table.concat({ ... }, ",")))
end

local function over_maximize(win)
    local rest = { key = windows.key(win) }
    state.resting = rest
    if not (allows("snap") and allows("snapLayouts")) then
        return
    end
    hl.timer(function()
        local there = state.resting == rest and windows.find(rest.key)
        local screen = there and there.monitor and windows.screen(there.monitor)
        if not screen then
            return
        end
        local row = M.titlebar_inset_for(there) > 0 and 0 or zones.OWN_TITLE_ROW
        rest.shown = true
        tell("rest", screen.name, round(there.at.x + there.size.x - zones.TITLEBAR_BUTTONS / 2 - screen.x),
            round(there.at.y + row - screen.y), rest.key)
    end, { timeout = REST_MS, type = "oneshot" })
end

local function off_maximize(how)
    local rest = state.resting
    state.resting = nil
    if rest and rest.shown then
        tell("rest", how)
    end
end

-- ── Snapped windows ───────────────────────────────────────────

function M.entries()
    return state.entries
end

function M.get_entry(win)
    return state.entries[windows.key(win)]
end

function M.is_managed(win)
    return windows.fullscreen(win) == windows.MAXIMIZED or M.get_entry(win) ~= nil
end

function M.is_maximized(win)
    local entry = M.get_entry(win)
    return windows.fullscreen(win) == windows.MAXIMIZED or entry ~= nil and entry.mode == "maximized"
end

local function is_rect(r)
    return type(r) == "table" and type(r.x) == "number" and type(r.y) == "number" and type(r.w) == "number" and type(r.h) == "number"
end

--- From before a reload: those that are whole and still stand so
function M.take_entries(kept)
    for key, entry in pairs(kept) do
        local win = is_rect(entry.target) and is_rect(entry.area) and zones.rect(entry.zone, entry.area, state.gap) and windows.find(key)
        local full = entry.mode == "maximized" and windows.MAXIMIZED or 0
        if win and win.floating and windows.fullscreen(win) == full then
            state.entries[key] = entry
        end
    end
end

function M.restore_geometry_for(win)
    local key = windows.key(win)
    local entry = state.entries[key]
    if entry and entry.restore then
        return entry.restore
    elseif win.floating and windows.fullscreen(win) == 0 then
        return windows.rect_of(win)
    end
    return state.last_free[key]
end

function M.unmaximize(win)
    if windows.fullscreen(win) == windows.MAXIMIZED then
        windows.leave_fullscreen(win)
    end
end

local function maximize(win)
    if windows.fullscreen(win) ~= windows.MAXIMIZED then
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = win }))
    end
end

local function forget_snapped(win, key)
    state.entries[key] = nil
    windows.tag(win, SNAPPED, false)
end

local function stand_in(win, zone, screen, area, restore, from_snapped)
    local target, full = zones.rect(zone, area, state.gap), zone == "maximize"
    if not full then
        windows.leave_fullscreen(win)
    end
    windows.ensure_floating(win)
    windows.bring_to(win, screen)
    if full then
        maximize(win)
    else
        windows.put(win, target)
    end
    windows.tag(win, SNAPPED, not full)
    state.entries[windows.key(win)] = {
        mode         = full and "maximized" or "snapped",
        zone         = zone,
        target       = target,
        area         = area,
        restore      = restore,
        from_snapped = from_snapped,
        monitor      = screen.name,
        workspace    = win.workspace and win.workspace.name or "",
    }
end

function M.snap_zone_to_window(zone, target, mon)
    local win = windows.find(target)
    mon = mon or win and win.monitor or hl.get_active_monitor()
    local screen = mon and (mon.w and mon or windows.screen(mon))
    if not win or win.mapped == false or not screen then
        return false
    end
    local area, before = area_for(win, screen), M.get_entry(win)
    if not zones.rect(zone, area, state.gap) then
        return false
    end
    stand_in(win, zone, screen, area, M.restore_geometry_for(win), before ~= nil and before.mode == "snapped")
    return true
end

local function carry(win, entry, zone, from, target, area)
    entry.target = zones.carried(zone, from, target, area, state.gap)
    entry.area = area
    windows.put(win, entry.target)
end

--- The room of a screen changed: taskbar, scale, another screen
function M.follow_room()
    for key, entry in pairs(state.entries) do
        local win = entry.mode == "snapped" and windows.find(key)
        local mon = win and win.monitor
        local in_place = mon and mon.name ~= "FALLBACK" and win.floating and windows.fullscreen(win) == 0
            and not (win.workspace and win.workspace.special)
        local area = in_place and area_for(win, windows.screen(mon))
        if area and not windows.near(area, entry.area, 0) then
            entry.monitor = mon.name
            carry(win, entry, entry.zone, entry.area, entry.target, area)
        end
    end
end

--- was: { zone, from_snapped, target, area } of keep_places in floating.lua
function M.put_back(win, r, was)
    windows.leave_fullscreen(win)
    windows.ensure_floating(win)
    windows.put(win, r)
    state.last_free[windows.key(win)] = r
    if not was.zone then
        return
    end
    local screen = windows.screen(win.monitor)
    local area = area_for(win, screen)
    stand_in(win, was.zone, screen, area, r, was.from_snapped)
    if was.target and was.area then
        carry(win, M.get_entry(win), was.zone, was.area, was.target, area)
    end
end

local function stands_free(win, key, r)
    state.last_free[key] = r
    if state.on_free_move then
        state.on_free_move(win, r)
    end
end

local function to_free_place(win, key, entry)
    forget_snapped(win, key)
    local screen = win.monitor and windows.screen(win.monitor)
    if not screen then
        return
    end
    local bar, r = M.titlebar_inset_for(win), entry.restore
    if not r or not M.may_stay(r, bar, screen) then
        local area = M.usable_area(screen, 0, bar)
        local w, h = zones.restore_size(r, area)
        r = r and windows.into({ x = r.x, y = r.y, w = w, h = h }, area) or windows.centred(w, h, area)
    end
    windows.put(win, r)
    stands_free(win, key, r)
end

-- ── Snap Assist: the other windows for the free part ─────────

local function last_used_first(desktop, without)
    local out = {}
    for _, win in ipairs(hl.get_windows()) do
        if windows.key(win) ~= without and win.mapped ~= false and not win.hidden and not win.pinned
            and win.workspace and win.workspace.id == desktop.id then
            out[#out + 1] = win
        end
    end
    table.sort(out, function(a, b) return a.focus_history_id < b.focus_history_id end)
    return out
end

local function assist_for(win)
    local key = windows.key(win)
    local entry, mon = state.entries[key], win and win.monitor
    local desktop = mon and mon.active_workspace
    if not (state.enabled and allows("snap") and allows("snapAssist") and entry and entry.mode == "snapped" and desktop)
        or not win.workspace or win.workspace.id ~= desktop.id then
        return nil
    end
    local above, taken, others = { entry.target }, { entry.target }, {}
    for _, other in ipairs(last_used_first(desktop, key)) do
        local its = M.get_entry(other)
        if its and its.mode == "snapped" and zones.covered(its.target, above) <= ALREADY_COVERED then
            taken[#taken + 1] = its.target
        else
            others[#others + 1] = windows.key(other)
        end
        above[#above + 1] = windows.rect_of(other)
    end
    local screen = windows.screen(mon)
    local area = M.usable_area(screen, state.gap, 0)
    local zone = #others > 0 and zones.free_beside(entry.zone, area, state.gap, taken)
    return zone and { key = key, zone = zone, rect = zones.rect(zone, area, state.gap), mon = screen, others = others } or nil
end

local function offer(win)
    local before, now = state.offer, assist_for(win)
    state.offer = now
    if now then
        tell("assist", now.mon.name, now.rect.x - now.mon.x, now.rect.y - now.mon.y, now.rect.w, now.rect.h, table.concat(now.others, ","))
    elseif before then
        tell("assist", "clear")
    end
end

local function end_assist()
    if state.offer then
        offer(nil)
    end
end

local function assist_is_drawn()
    for _, layer in ipairs(hl.get_layers()) do
        if layer.mapped and layer.namespace:find("snap-assist", 1, true) then
            return true
        end
    end
    return false
end

-- ── What the user asks for ────────────────────────────────────

function M.snap_by_user(zone, target, mon)
    local win = windows.find(target)
    local done = M.snap_zone_to_window(zone, win, mon)
    offer(done and win or nil)
    return done
end

function M.pick(target)
    local now, win = state.offer, windows.find(target)
    if not now or not win then
        return false
    end
    hl.dispatch(hl.dsp.focus({ window = win }))
    windows.lay(win, "top")
    return M.snap_by_user(now.zone, win, now.mon)
end

function M.restore(target)
    local win = windows.find(target)
    local key = windows.key(win)
    if not key then
        return false
    end
    if state.offer and state.offer.key == key then
        end_assist()
    end
    if windows.fullscreen(win) == windows.MAXIMIZED then
        M.unmaximize(win)
        return true
    end
    local entry = state.entries[key]
    if not entry then
        return false
    end
    windows.leave_fullscreen(win)
    windows.ensure_floating(win)
    to_free_place(win, key, entry)
    return true
end

function M.toggle_maximize(target)
    local win = windows.find(target)
    if not win then
        return false
    elseif M.is_maximized(win) then
        return M.restore(win)
    end
    return M.snap_zone_to_window("maximize", win)
end

local function beside(win, side)
    local screen = win.monitor and windows.screen(win.monitor)
    local next_screen = screen and zones.screen_beside(screen, side, windows.screens())
    return M.snap_zone_to_window(next_screen and zones.OPPOSITE[side] or side, win, next_screen)
end

local ANSWERS = {
    stay     = function() return true end,
    restore  = function(win) return M.restore(win) end,
    minimize = function(win) return minimize.minimize(win) end,
    beside   = beside,
}

local function step(win, direction)
    local entry = M.get_entry(win)
    local zone = windows.fullscreen(win) == windows.MAXIMIZED and "maximize" or entry and entry.zone
    if not allows("snap") then
        if zones.OPPOSITE[direction] then
            return false
        end
        zone = zone == "maximize" and zone or nil
    end
    local steps = zones.STEPS[direction]
    local to = steps[zone] or steps.other
    local answer = ANSWERS[to]
    if answer then
        return answer(win, direction)
    end
    return M.snap_zone_to_window(to, win)
end

function M.arrow(direction, target)
    local win = windows.find(target)
    local done = win ~= nil and win.mapped ~= false and step(win, direction)
    offer(done and win or nil)
    return done
end

-- ── The left button ───────────────────────────────────────────

local drag = new_drag({
    entries              = M.entries,
    is_managed           = M.is_managed,
    restore_geometry_for = M.restore_geometry_for,
    snap_by_user         = M.snap_by_user,
    snap_zone            = M.snap_zone,
    titlebar_inset_for   = M.titlebar_inset_for,
    usable_area          = M.usable_area,
    allows               = allows,
    forget_snapped       = forget_snapped,
    stands_free          = stands_free,
    tell                 = tell,
    gap                  = function() return state.gap end,
    title_row            = function() return state.titlebar end,
})

M._on_drag_tick, M._on_button_release = drag.tick, drag.release

function M._on_button_press(target)
    if not state.enabled then
        return
    end
    local pos = windows.pointer()
    if state.offer then
        if pos and windows.contains(state.offer.rect, pos.x, pos.y) and assist_is_drawn() then
            return
        end
        end_assist()
    end
    drag.press(target or minimize.window_at_cursor(state.titlebar) or hl.get_active_window(), pos)
end

-- ── Start and end ─────────────────────────────────────────────

-- Once for each Lua state, and never touched again: Hyprland crashed over methods of a bind (Mouse-First, mousefirst.lua:88)
local function bind_button()
    if state.binds then
        return
    end
    state.binds = true
    hl.bind("mouse:272", function() M._on_button_press() end,
        { non_consuming = true, transparent = true, ignore_mods = true, description = "muda snap: track left button press" })
    hl.bind("mouse:272", function() M._on_button_release() end,
        { non_consuming = true, transparent = true, ignore_mods = true, release = true, description = "muda snap: track left button release" })
end

local ON_TITLE_BAR = {
    press   = function(win) M._on_button_press(win) end,
    release = function() M._on_button_release() end,
    over    = over_maximize,
    left    = function() off_maximize("left") end,
    clear   = function() off_maximize("clear") end,
}

local function listen_to_title_bars(on)
    local bars = title_bars()
    if bars then
        bars.set_drag_hook(on and function(what, win)
            local answer = ON_TITLE_BAR[what]
            if answer then
                answer(win)
            end
        end or nil)
    end
end

local function on_close(win)
    local key = windows.key(win)
    state.entries[key], state.last_free[key] = nil, nil
    if state.resting and state.resting.key == key then
        off_maximize("clear")
    end
    if state.offer then
        offer(key ~= state.offer.key and windows.find(state.offer.key) or nil)
    end
end

local function on_active(win, reason)
    if not win then
        return
    end
    if state.offer and reason ~= windows.POINTER_PASSED_BY and windows.key(win) ~= state.offer.key then
        end_assist()
    end
    if win.floating and windows.fullscreen(win) == 0 and not M.get_entry(win) then
        state.last_free[windows.key(win)] = windows.rect_of(win)
    end
end

local function on_fullscreen(win)
    local key = windows.key(win)
    local entry = state.entries[key]
    if not entry or entry.mode ~= "maximized" or windows.fullscreen(win) ~= 0 then
        return
    end
    if entry.from_snapped and entry.restore then
        to_free_place(win, key, entry)
    else
        state.entries[key] = nil
    end
end

function M.set_free_move_hook(callback)
    state.on_free_move = callback
end

function M.enable(loose)
    M.read_options()
    state.gap = loose and loose.gap or state.gap
    state.titlebar = loose and loose.titlebar_height or state.titlebar
    if state.enabled then
        return
    end
    state.enabled = true
    bind_button()
    listen_to_title_bars(true)
    state.subscriptions = {
        hl.on("window.close", on_close),
        hl.on("window.active", on_active),
        hl.on("window.fullscreen", on_fullscreen),
        hl.on("workspace.active", end_assist),
        hl.on("input.keyboard.key", function(_, _, how)
            if how == KEY_PRESSED then
                end_assist()
            end
        end),
    }
end

function M.disable()
    end_assist()
    off_maximize("clear")
    state.enabled = false
    drag.stop()
    listen_to_title_bars(false)
    for _, win in ipairs(hl.get_windows()) do
        if windows.has_tag(win, SNAPPED) then
            windows.tag(win, SNAPPED, false)
        end
    end
    state.entries = {}
    for _, subscription in ipairs(state.subscriptions) do
        subscription:remove()
    end
    state.subscriptions = {}
end

return M
