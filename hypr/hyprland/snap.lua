-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Snapping as in Windows: fields at the edges while dragging, Super and the arrows, layouts, Snap Assist.
-- Runs only in a style with loose windows (profiles.lua). The fields themselves are in zones.lua.
-- From: Mouse-First (src/js/geometry.js, src/lua/mousefirst.lua, MIT) for restoring under the pointer and the binds,
-- hyprtoggle (src/edge_action.cpp, MIT) for the edge between two screens, OmaFloat (profile/profile.lua, MIT)
-- for the room of the title bar.

local files    = require("utils.files")
local windows  = require("utils.windows")
local minimize = require("hyprland.minimize")
local zones    = require("hyprland.zones")

local clamp, round = windows.clamp, windows.round

local M = {}

local SNAPPED          = "muda-snapped"
local MIN_W, MIN_H     = 320, 240
local RESTORE_W        = 0.6
local RESTORE_H        = 0.65
local DRAG_THRESHOLD   = 4
local STILL            = 2
local TICK_MS          = 16
local CURSOR_EDGE      = 1
local CURSOR_CORNER    = 48
local OWN_TITLE_ROW    = 48
local TITLEBAR_BUTTONS = 138
local LAYOUTS_REACH    = 360
local SEEN_MS          = 160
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
    drag          = nil,
    timer         = nil,
    preview       = "clear",
    layouts       = "clear",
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

--- mon: a monitor or its rectangle. What bars and panels leave free, without `gap` at each side and the title bar
function M.usable_area(mon, gap, title_bar)
    local screen = mon.w and mon or windows.screen(mon)
    if not screen then
        return nil
    end
    local taken = screen.reserved
    return windows.rect(
        screen.x + taken.left + gap,
        screen.y + taken.top + gap + title_bar,
        screen.w - taken.left - taken.right - 2 * gap,
        screen.h - taken.top - taken.bottom - 2 * gap - title_bar
    )
end

local function area_for(win, screen)
    return M.usable_area(screen, state.gap, M.titlebar_inset_for(win))
end

local function screen_at(screens, x, y)
    local best, least = nil, math.huge
    for _, screen in ipairs(screens) do
        if windows.contains(screen, x, y) then
            return screen
        end
        local dx = math.max(screen.x - x, 0, x - (screen.x + screen.w))
        local dy = math.max(screen.y - y, 0, y - (screen.y + screen.h))
        local far = dx * dx + dy * dy
        if far < least then
            best, least = screen, far
        end
    end
    return best
end

local function screen_beside(screen, side, screens, x, y)
    x, y = x or screen.x + screen.w / 2, y or screen.y + screen.h / 2
    x = side == "left" and screen.x - 1 or side == "right" and screen.x + screen.w + 1 or x
    y = side == "top" and screen.y - 1 or y
    for _, other in ipairs(screens) do
        if other.name ~= screen.name and windows.contains(other, x, y) then
            return other
        end
    end
    return nil
end

function M.snap_zone(screen, cursor, screens)
    local function at(side, touches)
        return touches and not screen_beside(screen, side, screens, cursor.x, cursor.y)
    end
    local side = at("left", cursor.x <= screen.x + CURSOR_EDGE) and "left"
        or at("right", cursor.x >= screen.x + screen.w - 1 - CURSOR_EDGE) and "right"
    if side then
        if cursor.y <= screen.y + screen.reserved.top + CURSOR_CORNER then
            return "top-" .. side
        elseif cursor.y >= screen.y + screen.h - screen.reserved.bottom - CURSOR_CORNER then
            return "bottom-" .. side
        end
        return side
    end
    return allows("snapTop") and at("top", cursor.y <= screen.y + CURSOR_EDGE) and "maximize" or nil
end

--- Whether a window may stand there: its middle on this screen, its title to be seen on one of them
function M.may_stay(r, bar, mon)
    local screens = windows.screens()
    local nearest = screen_at(screens, r.x + r.w / 2, r.y + r.h / 2)
    if not nearest or not mon or nearest.name ~= mon.name then
        return false
    end
    for _, screen in ipairs(screens) do
        if r.x < screen.x + screen.w and r.x + r.w > screen.x
            and r.y - bar < screen.y + screen.h and r.y - bar + OWN_TITLE_ROW > screen.y then
            return true
        end
    end
    return false
end

local function title_in_reach(r, bar, screen)
    local area, taken = M.usable_area(screen, 0, 0), screen.reserved
    local row = bar > 0 and bar or state.titlebar
    local top = clamp(r.y - bar, area.y, area.y + area.h - row)
    local min_x = taken.left > 0 and area.x + TITLEBAR_BUTTONS + OWN_TITLE_ROW - r.w or -math.huge
    local max_x = taken.right > 0 and area.x + area.w - OWN_TITLE_ROW or math.huge
    return windows.rect(clamp(r.x, min_x, max_x), top + bar, r.w, r.h)
end

function M.default_restore_size(area)
    return { w = round(area.w * RESTORE_W), h = round(area.h * RESTORE_H) }
end

local function restore_size(remembered, area)
    local size = remembered or M.default_restore_size(area)
    return round(clamp(size.w, math.min(MIN_W, area.w), area.w)), round(clamp(size.h, math.min(MIN_H, area.h), area.h))
end

-- ── What the shell draws ──────────────────────────────────────

local function tell(topic, ...)
    hl.dispatch(hl.dsp.event("muda-snap>>" .. topic .. ">>" .. table.concat({ ... }, ",")))
end

local function tell_changed(topic, key, ...)
    local text = table.concat({ ... }, ",")
    if text ~= state[key] then
        state[key] = text
        tell(topic, text)
    end
end

local function show_preview(screen, zone)
    if not zone then
        return tell_changed("preview", "preview", "clear")
    end
    local r = zones.rect(zone, M.usable_area(screen, state.gap, 0), state.gap)
    tell_changed("preview", "preview", screen.name, zone, r.x - screen.x, r.y - screen.y, r.w, r.h)
end

local function show_layouts(screen, pos, key)
    local y = pos.y - screen.y - screen.reserved.top
    if allows("snap") and y <= LAYOUTS_REACH then
        tell_changed("layouts", "layouts", screen.name, pos.x - screen.x, y, key)
    else
        tell_changed("layouts", "layouts", "clear")
    end
end

local function hide_layouts(how)
    if state.layouts ~= "clear" then
        tell("layouts", how)
        state.layouts = "clear"
    end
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
        local row = M.titlebar_inset_for(there) > 0 and 0 or OWN_TITLE_ROW
        rest.shown = true
        tell("rest", screen.name, round(there.at.x + there.size.x - TITLEBAR_BUTTONS / 2 - screen.x),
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

local function leave_fullscreen(win)
    if windows.fullscreen(win) ~= 0 then
        hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = win }))
    end
end

function M.unmaximize(win)
    if windows.fullscreen(win) == windows.MAXIMIZED then
        leave_fullscreen(win)
    end
end

local function maximize(win)
    if windows.fullscreen(win) ~= windows.MAXIMIZED then
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = win }))
    end
end

local function ensure_floating(win)
    if not win.floating then
        windows.float(win, true)
    end
end

local function bring_to(win, screen)
    local desktop = screen.monitor.active_workspace
    if desktop and not (win.monitor and win.monitor.name == screen.name) then
        windows.to_workspace(win, desktop.addressable_name, true)
    end
end

local function forget_snapped(win, key)
    state.entries[key] = nil
    windows.tag(win, SNAPPED, false)
end

local function stand_in(win, zone, screen, area, restore, from_snapped)
    local target, full = zones.rect(zone, area, state.gap), zone == "maximize"
    if not full then
        leave_fullscreen(win)
    end
    ensure_floating(win)
    bring_to(win, screen)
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
    entry.target = zones.carried(zone, from, target, area, state.gap, MIN_W, MIN_H)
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
    leave_fullscreen(win)
    ensure_floating(win)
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
        local w, h = restore_size(r, area)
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
    leave_fullscreen(win)
    ensure_floating(win)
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
    local next_screen = screen and screen_beside(screen, side, windows.screens())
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

-- ── Drag ──────────────────────────────────────────────────────

local function pointer()
    local at = hl.get_cursor_pos()
    return at and { x = round(at.x), y = round(at.y) }
end

local function is_on_title_bar(win, pos)
    local bar, r = M.titlebar_inset_for(win), windows.rect_of(win)
    return bar > 0 and windows.contains({ x = r.x, y = r.y - bar, w = r.w - TITLEBAR_BUTTONS, h = bar }, pos.x, pos.y)
end

-- Hyprland tells Lua nothing of a window that is being dragged: looked at while the button is held
local function watch(on)
    if state.timer then
        state.timer:set_enabled(on)
    elseif on then
        state.timer = hl.timer(function() M._on_drag_tick() end, { timeout = TICK_MS, type = "repeat" })
    end
end

function M._on_button_press(target)
    if not state.enabled then
        return
    end
    local pos = pointer()
    if state.offer then
        if pos and windows.contains(state.offer.rect, pos.x, pos.y) then
            return
        end
        end_assist()
    end
    local win = target or minimize.window_at_cursor(state.titlebar) or hl.get_active_window()
    state.drag = nil
    if not win or not pos then
        return
    end
    local r = windows.rect_of(win)
    local on_title_row = pos.y < r.y + OWN_TITLE_ROW
    state.drag = {
        key          = windows.key(win),
        pressed_at   = pos,
        from         = r,
        on_title_row = on_title_row,
        maximized    = on_title_row and windows.fullscreen(win) == windows.MAXIMIZED,
        restore      = M.restore_geometry_for(win),
        neighbours   = nil, -- key -> { from, now } while an edge between snapped windows moves
        moving       = false,
        held         = nil, -- { pos, rect } once we move the window and not Hyprland
        zone         = nil,
        screen       = nil,
        field        = nil, -- one zone on one screen, new each time the pointer comes to it
        seen         = nil, -- the field whose picture stood long enough
    }
    watch(true)
end

local function has_other_size(a, b)
    return math.abs(a.w - b.w) > STILL or math.abs(a.h - b.h) > STILL
end

local function has_other_place(a, b)
    return math.abs(a.x - b.x) >= STILL or math.abs(a.y - b.y) >= STILL
end

-- With extend_border_grab_area Hyprland may resize the snapped window at the other side of the gap
local function take_the_one_that_resizes(d)
    for key, entry in pairs(state.entries) do
        local win = key ~= d.key and entry.mode == "snapped" and windows.find(key)
        if win and has_other_size(windows.rect_of(win), entry.target) then
            d.key, d.from = key, entry.target
            return win
        end
    end
    return nil
end

local function snapped_beside(key)
    local own, out = state.entries[key], {}
    for other, entry in pairs(allows("snapResize") and state.entries or {}) do
        if other ~= key and entry.mode == "snapped" and entry.monitor == own.monitor and entry.workspace == own.workspace then
            out[other] = { from = entry.target }
        end
    end
    return out
end

local function resize_neighbours(d, now)
    local entry = state.entries[d.key]
    if not entry or entry.mode ~= "snapped" then
        return
    end
    d.neighbours = d.neighbours or snapped_beside(d.key)
    for key, each in pairs(d.neighbours) do
        local r, win = zones.follow_edge(d.from, now, each.from, state.gap), windows.find(key)
        if r and win then
            each.now = r
            windows.put(win, r)
        end
    end
end

local function pull_loose(d, win, size, pos, screen)
    local bar = M.titlebar_inset_for(win)
    local w, h = restore_size(size, M.usable_area(screen, 0, bar))
    local across = clamp((d.pressed_at.x - d.from.x) / d.from.w, 0.1, 0.9)
    local below = clamp(d.pressed_at.y - d.from.y, -bar, 32)
    local r = windows.rect(pos.x - w * across, pos.y - below, w, h)
    hl.dispatch(hl.dsp.window.drag())
    leave_fullscreen(win)
    ensure_floating(win)
    forget_snapped(win, d.key)
    windows.put(win, r)
    d.held = { pos = pos, rect = r }
end

-- At the first movement Hyprland makes a maximized window small by itself and puts its middle under the pointer
local function is_small_by_itself(d, win, far)
    return d.maximized and far and windows.fullscreen(win) ~= windows.MAXIMIZED
end

local function begins_to_move(d, win, now, pos)
    local far = math.sqrt((pos.x - d.pressed_at.x) ^ 2 + (pos.y - d.pressed_at.y) ^ 2) >= DRAG_THRESHOLD
    local small = is_small_by_itself(d, win, far)
    if not small and has_other_size(now, d.from) then
        resize_neighbours(d, now)
        return false
    end
    local moves = small or has_other_place(now, d.from) or far and M.is_managed(win) and is_on_title_bar(win, d.pressed_at)
    local screen = moves and (small or M.is_managed(win)) and screen_at(windows.screens(), pos.x, pos.y)
    if screen then
        pull_loose(d, win, small and now or d.restore, pos, screen)
    end
    return moves
end

local function look_at_field(d, pos)
    local screens = windows.screens()
    local screen = screen_at(screens, pos.x, pos.y)
    if not screen then
        return
    end
    local zone = allows("snap") and M.snap_zone(screen, pos, screens) or nil
    if zone ~= d.zone or not d.screen or screen.name ~= d.screen.name then
        local field = {}
        d.field, d.seen = field, nil
        hl.timer(function() d.seen = field end, { timeout = SEEN_MS, type = "oneshot" })
    end
    d.zone, d.screen = zone, screen
    show_preview(screen, zone)
    show_layouts(screen, pos, d.key)
end

function M._on_drag_tick()
    local d = state.drag
    if not d then
        return watch(false)
    end
    local win, pos = windows.find(d.key), pointer()
    if not win or win.mapped == false then
        state.drag = nil
        show_preview(nil, nil)
        hide_layouts("clear")
        return watch(false)
    elseif not pos then
        return
    end
    local now = windows.rect_of(win)
    if not d.moving and not d.neighbours and not has_other_size(now, d.from) and not has_other_place(now, d.from) then
        win = take_the_one_that_resizes(d) or win
        now = windows.rect_of(win)
    end
    d.moving = d.moving or begins_to_move(d, win, now, pos)
    if not d.moving then
        return
    end
    if d.held then
        windows.move(win, d.held.rect.x + pos.x - d.held.pos.x, d.held.rect.y + pos.y - d.held.pos.y)
    end
    look_at_field(d, pos)
end

-- Hyprland keeps the release that ends a drag. kitty then believes the button is still held and drops the next press
local function tell_released(d, win)
    if d.on_title_row and windows.has_tag(win, "muda-own-frame") then
        hl.dispatch(hl.dsp.send_key_state({ mods = "", key = "mouse:272", state = "up", window = win }))
    end
end

local function keep_new_sizes(d, win)
    local function keep(key, r)
        if r and state.entries[key] then
            state.entries[key].target = r
        end
    end
    keep(d.key, windows.rect_of(win))
    for key, each in pairs(d.neighbours) do
        keep(key, each.now)
    end
end

local function let_go(win, key)
    local screens, was, pos = windows.screens(), windows.rect_of(win), pointer()
    local bar, r = M.titlebar_inset_for(win), was
    local under_title = pos and screen_at(screens, clamp(pos.x, r.x, r.x + r.w - 1), r.y - bar)
    if under_title then
        r = title_in_reach(r, bar, under_title)
    end
    local screen = screen_at(screens, was.x + was.w / 2, was.y + was.h / 2)
    local goes = screen and not (win.monitor and win.monitor.name == screen.name)
    if goes then
        bring_to(win, screen)
    end
    if goes or not windows.near(r, was, 0) then
        windows.put(win, r)
    end
    stands_free(win, key, r)
end

function M._on_button_release()
    local d = state.drag
    state.drag = nil
    watch(false)
    show_preview(nil, nil)
    hide_layouts(d and d.moving and not d.zone and "drop" or "clear")
    local win = d and windows.find(d.key)
    if not win or win.mapped == false then
        return
    end
    tell_released(d, win)
    if d.moving and d.zone and d.seen == d.field then
        M.snap_by_user(d.zone, win, d.screen)
    elseif d.moving then
        let_go(win, d.key)
    elseif d.neighbours then
        keep_new_sizes(d, win)
    end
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
    state.drag = nil
    watch(false)
    show_preview(nil, nil)
    hide_layouts("clear")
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
