-- SPDX-License-Identifier: GPL-3.0-or-later
-- A window under the pointer: the field at an edge, the layouts above, a snapped window pulled loose, the edge between two.
-- From: snap.lua, which had it beside places and keys; Mouse-First (src/lua/mousefirst.lua, MIT) for restoring under the pointer

local windows = require("utils.windows")
local zones   = require("hyprland.zones")

local clamp = windows.clamp

local DRAG_THRESHOLD_SQ = 16
local STILL          = 2
local TICK_MS        = 16
local LAYOUTS_REACH  = 360
local SEEN_MS        = 160

return function(snap)

local M = {}

local state = { drag = nil, timer = nil, preview = "clear", layouts = "clear" }

local function tell_changed(topic, key, ...)
    local text = table.concat({ ... }, ",")
    if text ~= state[key] then
        state[key] = text
        snap.tell(topic, text)
    end
end

local function show_preview(screen, zone)
    if not zone then
        return tell_changed("preview", "preview", "clear")
    end
    local r = zones.rect(zone, snap.usable_area(screen, snap.gap(), 0), snap.gap())
    tell_changed("preview", "preview", screen.name, zone, r.x - screen.x, r.y - screen.y, r.w, r.h)
end

local function show_layouts(screen, pos, key)
    local y = pos.y - screen.y - screen.reserved.top
    if snap.allows("snap") and y <= LAYOUTS_REACH then
        tell_changed("layouts", "layouts", screen.name, pos.x - screen.x, y, key)
    else
        tell_changed("layouts", "layouts", "clear")
    end
end

local function hide_layouts(how)
    if state.layouts ~= "clear" then
        snap.tell("layouts", how)
        state.layouts = "clear"
    end
end

local function is_on_title_bar(win, pos)
    local bar, r = snap.titlebar_inset_for(win), windows.rect_of(win)
    return bar > 0 and windows.contains({ x = r.x, y = r.y - bar, w = r.w - zones.TITLEBAR_BUTTONS, h = bar }, pos.x, pos.y)
end

local function has_other_size(a, b)
    return math.abs(a.w - b.w) > STILL or math.abs(a.h - b.h) > STILL
end

local function has_other_place(a, b)
    return math.abs(a.x - b.x) >= STILL or math.abs(a.y - b.y) >= STILL
end

-- With extend_border_grab_area Hyprland may resize the snapped window at the other side of the gap
local function take_the_one_that_resizes(d)
    for key, entry in pairs(snap.entries()) do
        local win = key ~= d.key and entry.mode == "snapped" and windows.find(key)
        if win and has_other_size(windows.rect_of(win), entry.target) then
            d.key, d.from = key, entry.target
            return win
        end
    end
    return nil
end

local function snapped_beside(key)
    local own, out = snap.entries()[key], {}
    for other, entry in pairs(snap.allows("snapResize") and snap.entries() or {}) do
        if other ~= key and entry.mode == "snapped" and entry.monitor == own.monitor and entry.workspace == own.workspace then
            out[other] = { from = entry.target }
        end
    end
    return out
end

local function with_title(r, bar)
    return windows.rect(r.x, r.y - bar, r.w, r.h + bar)
end

local function resize_neighbours(d, now)
    local entry = snap.entries()[d.key]
    if not entry or entry.mode ~= "snapped" then
        return
    end
    d.neighbours = d.neighbours or snapped_beside(d.key)
    local dragged = windows.find(d.key)
    local bar = dragged and snap.titlebar_inset_for(dragged) or 0
    local before, after = with_title(d.from, bar), with_title(now, bar)
    for key, each in pairs(d.neighbours) do
        local win = windows.find(key)
        local its_bar = win and snap.titlebar_inset_for(win)
        local r = win and zones.follow_edge(before, after, with_title(each.from, its_bar), snap.gap())
        if r then
            each.now = with_title(r, -its_bar)
            windows.put(win, each.now)
        end
    end
end

local function pull_loose(d, win, size, pos, screen)
    local bar = snap.titlebar_inset_for(win)
    local w, h = zones.restore_size(size, snap.usable_area(screen, 0, bar))
    local across = clamp((d.pressed_at.x - d.from.x) / d.from.w, 0.1, 0.9)
    local below = clamp(d.pressed_at.y - d.from.y, -bar, 32)
    local r = windows.rect(pos.x - w * across, pos.y - below, w, h)
    hl.dispatch(hl.dsp.window.drag())
    windows.leave_fullscreen(win)
    windows.ensure_floating(win)
    snap.forget_snapped(win, d.key)
    windows.put(win, r)
    if not snap.start_move(win) then
        d.held = { pos = pos, rect = r }
    end
end

-- At the first movement Hyprland makes a maximized window small by itself and puts its middle under the pointer
local function is_small_by_itself(d, win, far)
    return d.maximized and far and windows.fullscreen(win) ~= windows.MAXIMIZED
end

local function begins_to_move(d, win, now, pos)
    local dx, dy = pos.x - d.pressed_at.x, pos.y - d.pressed_at.y
    local far = dx * dx + dy * dy >= DRAG_THRESHOLD_SQ
    local small = is_small_by_itself(d, win, far)
    if not small and has_other_size(now, d.from) then
        resize_neighbours(d, now)
        return false
    end
    local moves = small or has_other_place(now, d.from) or far and snap.is_managed(win) and is_on_title_bar(win, d.pressed_at)
    local screen = moves and (small or snap.is_managed(win)) and zones.screen_at(windows.screens(), pos.x, pos.y)
    if screen then
        pull_loose(d, win, small and (d.kept_by_us or now) or d.restore, pos, screen)
    end
    return moves
end

local function look_at_field(d, pos)
    local screens = windows.screens()
    local screen = zones.screen_at(screens, pos.x, pos.y)
    if not screen then
        return
    end
    local zone = snap.allows("snap") and snap.snap_zone(screen, pos, screens) or nil
    if zone ~= d.zone or not d.screen or screen.name ~= d.screen.name then
        local field = {}
        d.field, d.seen = field, nil
        hl.timer(function() d.seen = field end, { timeout = SEEN_MS, type = "oneshot" })
    end
    d.zone, d.screen = zone, screen
    show_preview(screen, zone)
    show_layouts(screen, pos, d.key)
end

-- Hyprland tells Lua nothing of a window that is being dragged: looked at while the button is held
local function watch(on)
    if state.timer then
        state.timer:set_enabled(on)
    elseif on then
        state.timer = hl.timer(function() M.tick() end, { timeout = TICK_MS, type = "repeat" })
    end
end

function M.tick()
    local d = state.drag
    if not d then
        return watch(false)
    end
    local win, pos = windows.find(d.key), windows.pointer()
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

function M.press(win, pos)
    state.drag = nil
    if not win or not pos then
        return
    end
    local r = windows.rect_of(win)
    local entry = snap.entries()[windows.key(win)]
    local on_title_row = pos.y < r.y + zones.OWN_TITLE_ROW
    state.drag = {
        key          = windows.key(win),
        pressed_at   = pos,
        from         = r,
        on_title_row = on_title_row,
        maximized    = on_title_row and windows.fullscreen(win) == windows.MAXIMIZED,
        restore      = snap.restore_geometry_for(win),
        kept_by_us   = entry and entry.restore,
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

-- Hyprland keeps the release that ends a drag. kitty then believes the button is still held and drops the next press
local function tell_released(d, win)
    if d.on_title_row and windows.has_tag(win, "muda-own-frame") then
        hl.dispatch(hl.dsp.send_key_state({ mods = "", key = "mouse:272", state = "up", window = win }))
    end
end

local function keep_new_sizes(d, win)
    local function keep(key, r)
        if r and snap.entries()[key] then
            snap.entries()[key].target = r
        end
    end
    keep(d.key, windows.rect_of(win))
    for key, each in pairs(d.neighbours) do
        keep(key, each.now)
    end
end

local function let_go(win, key)
    local screens, was, pos = windows.screens(), windows.rect_of(win), windows.pointer()
    local bar, r = snap.titlebar_inset_for(win), was
    local under_title = pos and zones.screen_at(screens, clamp(pos.x, r.x, r.x + r.w - 1), r.y - bar)
    if under_title then
        r = zones.title_in_reach(r, bar, under_title, snap.title_row())
    end
    local screen = zones.screen_at(screens, was.x + was.w / 2, was.y + was.h / 2)
    local goes = screen and not (win.monitor and win.monitor.name == screen.name)
    if goes then
        windows.bring_to(win, screen)
    end
    if goes or not windows.near(r, was, 0) then
        windows.put(win, r)
    end
    snap.stands_free(win, key, r)
end

function M.release()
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
        snap.snap_by_user(d.zone, win, d.screen)
    elseif d.moving then
        let_go(win, d.key)
    elseif d.neighbours then
        keep_new_sizes(d, win)
    end
end

function M.stop()
    state.drag = nil
    watch(false)
    show_preview(nil, nil)
    hide_layouts("clear")
end

return M

end
