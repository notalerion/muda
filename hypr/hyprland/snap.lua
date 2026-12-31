-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Windows-style snapping, drag-to-edge/corner preview, Super+Arrows state
-- machine, and drag-to-restore for Hyprland (active only while the `windows`
-- profile is enabled).
--
-- Geometry helpers (usable_area, zone_rect, snap_zone, is_breaking,
-- restore_size, restore_under_cursor, follow_edge) and non-consuming mouse:272
-- drag handover adapted from Mouse-First (src/js/geometry.js,
-- src/lua/mousefirst.lua, MIT).
-- Adjacent-monitor edge guard adapted from hyprtoggle (src/edge_action.cpp, MIT).
-- Title-bar top inset adapted from OmaFloat (profile/profile.lua, MIT).

local fn       = require("utils.functions")
local minimize = require("hyprland.minimize")
local json     = require("utils.json")

local M = {}

local DRAG_THRESHOLD   = 4
local BREAK_MARGIN     = 45
local EDGE_TOUCH       = 6
local CURSOR_EDGE      = 16
local CURSOR_CORNER    = 48
local MATCH_TOLERANCE  = 6
local RESTORE_W_RATIO  = 0.6
local RESTORE_H_RATIO  = 0.65
local MIN_W            = 320
local MIN_H            = 240
local DOUBLE_CLICK_MS  = 350
local DOUBLE_CLICK_PX  = 6
local DEFAULT_GAP      = 4
local DEFAULT_TITLEBAR = 30
local TITLEBAR_BTN_W   = 138
local LAYOUTS_REACH    = 360

-- CSD apps draw their own title bars and do not have a hyprbars bar above at.y.
local CSD_CLASS_PATTERNS = {
    "^firefox$", "^chromium$", "^google%-chrome$", "^brave%-browser$",
    "^vivaldi%-stable$", "^org%.gnome%.", "^code$", "^electron$",
    "^discord$", "^equibop$", "^vesktop$", "^Spotify$",
}

local state = {
    enabled          = false,
    gap              = DEFAULT_GAP,
    titlebar_height  = DEFAULT_TITLEBAR,
    top_maximizes    = true,
    snap             = true, -- off: no zones at the edges and none for Super+Left and Right
    resize_together  = true,
    assist           = true,
    offer            = nil,  -- { key, zone, rect, mon, others } while the free part shows the other windows
    entries          = {},   -- key -> { mode, zone, target, restore, monitor, workspace }
    last_free        = {},   -- key -> rect
    binds_installed  = false,
    last_layouts     = "clear",
    timer            = nil,
    click_timer      = nil,
    subscriptions    = {},
    button_down      = false,
    drag             = nil,  -- active drag session while button_down
    last_click       = nil,  -- { key, x, y } cleared by 350 ms wall-clock oneshot timer
    last_preview_key = "",
    on_free_move     = nil,  -- optional callback(win, rect) registered by floating.lua
}

local function round(n)
    return math.floor((tonumber(n) or 0) + 0.5)
end

local function clamp(v, lo, hi)
    if hi < lo then
        return lo
    end
    if v < lo then
        return lo
    end
    if v > hi then
        return hi
    end
    return v
end

local function make_rect(x, y, w, h)
    return {
        x = round(x),
        y = round(y),
        w = math.max(1, round(w)),
        h = math.max(1, round(h)),
    }
end

local function read_vec2(vec)
    if type(vec) ~= "table" and type(vec) ~= "userdata" then
        return nil
    end
    local x = vec.x ~= nil and vec.x or vec[1]
    local y = vec.y ~= nil and vec.y or vec[2]
    if type(x) ~= "number" or type(y) ~= "number" then
        return nil
    end
    return { x = x, y = y }
end

local function normalize_address(addr)
    if type(addr) ~= "string" or addr == "" then
        return nil
    end
    local clean = addr:gsub("^address:", "")
    if clean == "" then
        return nil
    end
    if not clean:match("^0[xX]") then
        clean = "0x" .. clean
    end
    return clean:lower()
end

local function window_key(win)
    if not win then
        return nil
    end
    local norm = normalize_address(win.address)
    if norm then
        return norm
    end
    if win.stable_id ~= nil then
        return tostring(win.stable_id)
    end
    return nil
end

local function resolve_window(target)
    if target == nil or target == "" then
        return hl.get_active_window and hl.get_active_window() or nil
    end
    local t = type(target)
    if t == "table" or t == "userdata" then
        return target
    end
    if t == "string" then
        local norm = normalize_address(target)
        local win = nil
        if hl.get_window then
            if norm then
                win = hl.get_window("address:" .. norm)
            end
            if not win then
                win = hl.get_window(target)
            end
        end
        if not win and hl.get_windows then
            for _, w in ipairs(hl.get_windows() or {}) do
                if (norm and window_key(w) == norm) or w.address == target or w.stable_id == target then
                    win = w
                    break
                end
            end
        end
        return win
    end
    return nil
end

local function parse_reserved(reserved)
    if type(reserved) ~= "table" and type(reserved) ~= "userdata" then
        return { left = 0, top = 0, right = 0, bottom = 0 }
    end
    if reserved.left ~= nil or reserved.top ~= nil or reserved.right ~= nil or reserved.bottom ~= nil then
        return {
            left   = tonumber(reserved.left) or 0,
            top    = tonumber(reserved.top) or 0,
            right  = tonumber(reserved.right) or 0,
            bottom = tonumber(reserved.bottom) or 0,
        }
    end
    -- Hyprland IPC array order: [left, top, right, bottom]
    return {
        left   = tonumber(reserved[1]) or 0,
        top    = tonumber(reserved[2]) or 0,
        right  = tonumber(reserved[3]) or 0,
        bottom = tonumber(reserved[4]) or 0,
    }
end

local function monitor_origin(mon)
    if not mon then
        return 0, 0
    end
    local x, y = mon.x, mon.y
    if type(x) ~= "number" or type(y) ~= "number" then
        local pos = read_vec2(mon.position)
        if pos then
            x = x or pos.x
            y = y or pos.y
        end
    end
    return tonumber(x) or 0, tonumber(y) or 0
end

local function is_csd_class(cls)
    if type(cls) ~= "string" or cls == "" then
        return false
    end
    for _, pat in ipairs(CSD_CLASS_PATTERNS) do
        if cls:match(pat) then
            return true
        end
    end
    return false
end

local function has_hyprbars()
    if not hl.get_loaded_plugins then
        return false
    end
    for _, p in ipairs(hl.get_loaded_plugins() or {}) do
        if p and p.name == "hyprbars" then
            return true
        end
    end
    return false
end

function M.titlebar_inset_for(win)
    if not has_hyprbars() then
        return 0
    end
    if win then
        local hb = hl.plugin and hl.plugin.hyprbars
        if hb and type(hb.has_bar) == "function" then
            local ok, has = pcall(hb.has_bar, win)
            if ok and has == false then
                return 0
            end
        elseif is_csd_class(win.class) then
            return 0
        end
    end
    if hl.get_config then
        local h = hl.get_config("plugin.hyprbars.bar_height")
        if type(h) == "number" then
            return h > 0 and h or 0
        end
    end
    return state.titlebar_height
end

-- Logical rectangle of a monitor in Hyprland global layout coordinates.
-- Note: in Hyprland 0.57.2 Lua, `mon.mode.{width,height}` is already rotated
-- by `mon.transform` whereas `mon.{width,height}` are raw physical pixels.
-- Prefer `mon.{width,height}` + transform swap so rotated outputs never double-swap.
function M.monitor_rect(mon)
    if not mon then
        return nil
    end
    local w, h
    if type(mon.width) == "number" and type(mon.height) == "number" and mon.width > 0 and mon.height > 0 then
        w, h = mon.width, mon.height
        local tr = mon.transform
        if type(tr) == "number" and (math.floor(tr) % 2 == 1) then
            w, h = h, w
        end
        local sc = (type(mon.scale) == "number" and mon.scale > 0) and mon.scale or 1
        w = math.floor(w / sc)
        h = math.floor(h / sc)
    else
        local sz = fn.logical_size(mon)
        if not sz then
            return nil
        end
        w, h = sz.width, sz.height
    end
    local mx, my = monitor_origin(mon)
    return {
        name     = mon.name or "",
        x        = round(mx),
        y        = round(my),
        w        = round(w),
        h        = round(h),
        reserved = parse_reserved(mon.reserved),
        monitor  = mon,
    }
end

local function all_monitor_rects()
    local out = {}
    for _, m in ipairs(hl.get_monitors and hl.get_monitors() or {}) do
        if m and m.enabled ~= false then
            local mr = M.monitor_rect(m)
            if mr then
                out[#out + 1] = mr
            end
        end
    end
    return out
end

function M.contains(r, px, py)
    return r ~= nil and px >= r.x and px < r.x + r.w and py >= r.y and py < r.y + r.h
end

function M.rects_match(a, b, tol)
    local t = tol or MATCH_TOLERANCE
    return a ~= nil and b ~= nil
        and math.abs(a.x - b.x) <= t
        and math.abs(a.y - b.y) <= t
        and math.abs(a.w - b.w) <= t
        and math.abs(a.h - b.h) <= t
end

function M.monitor_at(monitors, px, py)
    if not monitors or #monitors == 0 then
        return nil
    end
    local best, best_dist = nil, math.huge
    for _, m in ipairs(monitors) do
        local mr = m.w and m or M.monitor_rect(m)
        if mr then
            if M.contains(mr, px, py) then
                return mr
            end
            local dx = math.max(mr.x - px, 0, px - (mr.x + mr.w))
            local dy = math.max(mr.y - py, 0, py - (mr.y + mr.h))
            local d = dx * dx + dy * dy
            if d < best_dist then
                best_dist = d
                best = mr
            end
        end
    end
    return best
end

-- Usable workarea on `mon`: minus reserved (taskbar/panels), minus `gap`,
-- with optional `top_inset` for hyprbars title bars drawn above window.at.y.
function M.usable_area(mon, gap, top_inset)
    local mr = mon and (mon.w and mon or M.monitor_rect(mon)) or nil
    if not mr then
        return nil
    end
    local r = mr.reserved or { left = 0, top = 0, right = 0, bottom = 0 }
    local g = tonumber(gap) or 0
    local ti = math.max(0, tonumber(top_inset) or 0)
    local x = mr.x + r.left + g
    local y = mr.y + r.top + g + ti
    local w = math.max(1, mr.w - r.left - r.right - 2 * g)
    local h = math.max(1, mr.h - r.top - r.bottom - 2 * g - ti)
    return make_rect(x, y, w, h)
end

-- Check whether another monitor borders `mon_rect` on `side` at probe coordinate.
-- Adapted from hyprtoggle (src/edge_action.cpp): avoids false edge snaps on
-- shared seams between adjacent monitors.
function M.adjacent_monitor(mon_rect, side, monitors, probe_x, probe_y)
    if not mon_rect or not monitors then
        return nil
    end
    local px = probe_x or (mon_rect.x + mon_rect.w / 2)
    local py = probe_y or (mon_rect.y + mon_rect.h / 2)
    local tx, ty = px, py
    if side == "left" then
        tx = mon_rect.x - 1
    elseif side == "right" then
        tx = mon_rect.x + mon_rect.w + 1
    elseif side == "top" then
        ty = mon_rect.y - 1
    elseif side == "bottom" then
        ty = mon_rect.y + mon_rect.h + 1
    else
        return nil
    end
    for _, m in ipairs(monitors) do
        local mr = m.w and m or M.monitor_rect(m)
        if mr and mr.name ~= mon_rect.name and M.contains(mr, tx, ty) then
            return mr
        end
    end
    return nil
end

-- Target rectangle for a snap zone inside `area`, separated by `gap`.
-- Supports 8-way Aero Snap zones plus Windows 11 Snap Layout Picker zones.
function M.zone_rect(zone, area, gap)
    if not zone or not area then
        return nil
    end
    local g = math.max(0, tonumber(gap) or 0)
    local half_w = round((area.w - g) / 2)
    local rest_w = math.max(1, area.w - half_w - g)
    local right_x = area.x + half_w + g

    local half_h = round((area.h - g) / 2)
    local rest_h = math.max(1, area.h - half_h - g)
    local lower_y = area.y + half_h + g

    if zone == "maximize" then
        return make_rect(area.x, area.y, area.w, area.h)
    elseif zone == "left" then
        return make_rect(area.x, area.y, half_w, area.h)
    elseif zone == "right" then
        return make_rect(right_x, area.y, rest_w, area.h)
    elseif zone == "top" then
        return make_rect(area.x, area.y, area.w, half_h)
    elseif zone == "bottom" then
        return make_rect(area.x, lower_y, area.w, rest_h)
    elseif zone == "top-left" then
        return make_rect(area.x, area.y, half_w, half_h)
    elseif zone == "top-right" then
        return make_rect(right_x, area.y, rest_w, half_h)
    elseif zone == "bottom-left" then
        return make_rect(area.x, lower_y, half_w, rest_h)
    elseif zone == "bottom-right" then
        return make_rect(right_x, lower_y, rest_w, rest_h)
    elseif zone == "left-65" then
        local w1 = round((area.w - g) * 0.65)
        return make_rect(area.x, area.y, w1, area.h)
    elseif zone == "right-35" then
        local w1 = round((area.w - g) * 0.65)
        return make_rect(area.x + w1 + g, area.y, math.max(1, area.w - w1 - g), area.h)
    elseif zone == "third-left" or zone == "third-center" or zone == "third-right" then
        local w1 = round((area.w - 2 * g) / 3)
        local w2 = round((area.w - 2 * g - w1) / 2)
        local w3 = math.max(1, area.w - 2 * g - w1 - w2)
        if zone == "third-left" then
            return make_rect(area.x, area.y, w1, area.h)
        elseif zone == "third-center" then
            return make_rect(area.x + w1 + g, area.y, w2, area.h)
        else
            return make_rect(area.x + w1 + g + w2 + g, area.y, w3, area.h)
        end
    elseif zone == "quarter-25-left" or zone == "center-50" or zone == "quarter-25-right" then
        local w1 = round((area.w - 2 * g) * 0.25)
        local w2 = round((area.w - 2 * g) * 0.50)
        local w3 = math.max(1, area.w - 2 * g - w1 - w2)
        if zone == "quarter-25-left" then
            return make_rect(area.x, area.y, w1, area.h)
        elseif zone == "center-50" then
            return make_rect(area.x + w1 + g, area.y, w2, area.h)
        else
            return make_rect(area.x + w1 + g + w2 + g, area.y, w3, area.h)
        end
    elseif zone == "top-65" then
        local h1 = round((area.h - g) * 0.65)
        return make_rect(area.x, area.y, area.w, h1)
    elseif zone == "bottom-35" then
        local h1 = round((area.h - g) * 0.65)
        return make_rect(area.x, area.y + h1 + g, area.w, math.max(1, area.h - h1 - g))
    elseif zone == "vthird-top" or zone == "vthird-middle" or zone == "vthird-bottom" then
        local h1 = round((area.h - 2 * g) / 3)
        local h2 = round((area.h - 2 * g - h1) / 2)
        local h3 = math.max(1, area.h - 2 * g - h1 - h2)
        if zone == "vthird-top" then
            return make_rect(area.x, area.y, area.w, h1)
        elseif zone == "vthird-middle" then
            return make_rect(area.x, area.y + h1 + g, area.w, h2)
        else
            return make_rect(area.x, area.y + h1 + g + h2 + g, area.w, h3)
        end
    end
    return nil
end

function M.bounds(area, w, h)
    return {
        min_x = area.x,
        min_y = area.y,
        max_x = math.max(area.x, area.x + area.w - w),
        max_y = math.max(area.y, area.y + area.h - h),
    }
end

function M.clamp_into(r, area)
    local b = M.bounds(area, r.w, r.h)
    return make_rect(
        clamp(r.x, b.min_x, b.max_x),
        clamp(r.y, b.min_y, b.max_y),
        r.w,
        r.h
    )
end

function M.is_breaking(raw, area, mon_rect, cursor)
    if not raw or not area or not mon_rect or not cursor then
        return false
    end
    local b = M.bounds(area, raw.w, raw.h)
    return raw.x < b.min_x - BREAK_MARGIN
        or raw.x > b.max_x + BREAK_MARGIN
        or raw.y < b.min_y - BREAK_MARGIN
        or raw.y > b.max_y + BREAK_MARGIN
        or cursor.x < mon_rect.x - 10
        or cursor.x > mon_rect.x + mon_rect.w + 10
        or cursor.y < mon_rect.y - 10
        or cursor.y > mon_rect.y + mon_rect.h + 10
end

-- Determine snap zone while dragging. Respects adjacent monitors so moving a
-- window across a shared screen edge does not trigger an unintended snap.
-- Driven by pointer position against visual screen edges (never rejected when
-- the dragged window body extends past the screen edge under the cursor).
function M.snap_zone(raw, area, mon_rect, cursor, monitors, opts)
    if not area or not mon_rect or not cursor then
        return ""
    end
    if cursor.x < mon_rect.x - 10
        or cursor.x > mon_rect.x + mon_rect.w + 10
        or cursor.y < mon_rect.y - 10
        or cursor.y > mon_rect.y + mon_rect.h + 10 then
        return ""
    end

    local top_max = (opts and opts.top_maximizes ~= nil) and opts.top_maximizes or state.top_maximizes
    local r = mon_rect.reserved or { left = 0, top = 0, right = 0, bottom = 0 }
    local visual_left   = mon_rect.x + (tonumber(r.left) or 0)
    local visual_right  = mon_rect.x + mon_rect.w - (tonumber(r.right) or 0)
    local visual_top    = mon_rect.y + (tonumber(r.top) or 0)
    local visual_bottom = mon_rect.y + mon_rect.h - (tonumber(r.bottom) or 0)

    local at_left   = cursor.x <= visual_left + CURSOR_EDGE
    local at_right  = cursor.x >= visual_right - CURSOR_EDGE
    local at_top    = cursor.y <= visual_top + CURSOR_EDGE
    local at_bottom = cursor.y >= visual_bottom - CURSOR_EDGE

    if monitors then
        if at_left and M.adjacent_monitor(mon_rect, "left", monitors, cursor.x, cursor.y) then
            at_left = false
        end
        if at_right and M.adjacent_monitor(mon_rect, "right", monitors, cursor.x, cursor.y) then
            at_right = false
        end
        if at_top and M.adjacent_monitor(mon_rect, "top", monitors, cursor.x, cursor.y) then
            at_top = false
        end
        if at_bottom and M.adjacent_monitor(mon_rect, "bottom", monitors, cursor.x, cursor.y) then
            at_bottom = false
        end
    end

    if at_left and at_right then
        at_left = cursor.x < (visual_left + (visual_right - visual_left) / 2)
        at_right = not at_left
    end
    if at_top and at_bottom then
        at_top = cursor.y < (visual_top + (visual_bottom - visual_top) / 2)
        at_bottom = not at_top
    end

    local near_left   = cursor.x <= visual_left + CURSOR_CORNER
    local near_right  = cursor.x >= visual_right - CURSOR_CORNER
    local near_top    = cursor.y <= visual_top + CURSOR_CORNER
    local near_bottom = cursor.y >= visual_bottom - CURSOR_CORNER

    -- Corner zones take priority over edge zones (when edge is not shared).
    if (at_top and near_left) or (at_left and near_top) then
        return "top-left"
    end
    if (at_top and near_right) or (at_right and near_top) then
        return "top-right"
    end
    if (at_bottom and near_left) or (at_left and near_bottom) then
        return "bottom-left"
    end
    if (at_bottom and near_right) or (at_right and near_bottom) then
        return "bottom-right"
    end

    if at_left then
        return "left"
    end
    if at_right then
        return "right"
    end
    if at_top then
        return top_max and "maximize" or "top"
    end
    -- Bottom edge snaps to bottom half only on portrait screens; on landscape,
    -- the taskbar lives at the bottom so only bottom-left/right corners snap.
    if at_bottom and mon_rect.h > mon_rect.w then
        return "bottom"
    end
    return ""
end

function M.default_restore_size(area)
    return {
        w = round(area.w * RESTORE_W_RATIO),
        h = round(area.h * RESTORE_H_RATIO),
    }
end

function M.restore_size(remembered, area)
    local s = (remembered and remembered.w and remembered.h and remembered.w > 0 and remembered.h > 0)
        and remembered
        or M.default_restore_size(area)
    return {
        w = round(clamp(s.w, math.min(MIN_W, area.w), area.w)),
        h = round(clamp(s.h, math.min(MIN_H, area.h), area.h)),
    }
end

function M.restore_under_cursor(size, cursor, grab_ratio_x, grab_offset_y, area)
    local ratio = clamp(grab_ratio_x or 0.5, 0.1, 0.9)
    local off_y = clamp(grab_offset_y or 16, -64, math.max(0, size.h - 1))
    local b = M.bounds(area, size.w, size.h)
    return make_rect(
        clamp(cursor.x - size.w * ratio, b.min_x, b.max_x),
        clamp(cursor.y - off_y, b.min_y, b.max_y),
        size.w,
        size.h
    )
end

-- Adjacent snapped neighbor edge follow (adapted from Mouse-First geometry.js).
function M.follow_edge(before, after, other, gap)
    local g = math.max(0, tonumber(gap) or 0)
    local tol = MATCH_TOLERANCE * 2
    local r = { x = other.x, y = other.y, w = other.w, h = other.h }
    local changed = false
    local overlap_y = other.y < before.y + before.h and other.y + other.h > before.y
    local overlap_x = other.x < before.x + before.w and other.x + other.w > before.x

    if overlap_y and math.abs(other.x - (before.x + before.w + g)) <= tol
        and (after.x + after.w) ~= (before.x + before.w) then
        local right = other.x + other.w
        r.x = after.x + after.w + g
        r.w = right - r.x
        changed = true
    end
    if overlap_y and math.abs(other.x + other.w + g - before.x) <= tol and after.x ~= before.x then
        r.w = after.x - g - other.x
        changed = true
    end
    if overlap_x and math.abs(other.y - (before.y + before.h + g)) <= tol
        and (after.y + after.h) ~= (before.y + before.h) then
        local bottom = other.y + other.h
        r.y = after.y + after.h + g
        r.h = bottom - r.y
        changed = true
    end
    if overlap_x and math.abs(other.y + other.h + g - before.y) <= tol and after.y ~= before.y then
        r.h = after.y - g - other.y
        changed = true
    end

    if not changed or r.w < MIN_W / 2 or r.h < MIN_H / 2 then
        return nil
    end
    return make_rect(r.x, r.y, r.w, r.h)
end

-- ── Preview IPC ───────────────────────────────────────────────

local function emit_event(payload)
    if hl.dispatch and hl.dsp and hl.dsp.event then
        hl.dispatch(hl.dsp.event(payload))
    end
end

local function emit_preview(mon_rect, zone, target_rect)
    if not mon_rect or not zone or zone == "" or not target_rect then
        if state.last_preview_key ~= "" then
            state.last_preview_key = ""
            emit_event("muda-snap>>preview>>clear")
        end
        return
    end
    local rel_x = round(target_rect.x - mon_rect.x)
    local rel_y = round(target_rect.y - mon_rect.y)
    local key = table.concat({
        mon_rect.name, zone, rel_x, rel_y, round(target_rect.w), round(target_rect.h),
    }, ",")
    if key == state.last_preview_key then
        return
    end
    state.last_preview_key = key
    emit_event("muda-snap>>preview>>" .. key)
end

function M.clear_preview()
    emit_preview(nil, "", nil)
end

local function emit_layouts(what)
    if what ~= state.last_layouts then
        state.last_layouts = what
        emit_event("muda-snap>>layouts>>" .. what)
    end
end

local function offer_layouts(mon_rect, pos, key)
    local y = pos.y - mon_rect.y - (mon_rect.reserved and tonumber(mon_rect.reserved.top) or 0)
    if state.snap and y <= LAYOUTS_REACH then
        emit_layouts(table.concat({ mon_rect.name, round(pos.x - mon_rect.x), round(y), key }, ","))
    else
        emit_layouts("clear")
    end
end

-- ── Snap State & Window Manipulation ──────────────────────────

local function win_rect(win)
    local at = win and read_vec2(win.at) or nil
    local sz = win and read_vec2(win.size) or nil
    if not at or not sz then
        return nil
    end
    return make_rect(at.x, at.y, sz.x, sz.y)
end

function M.get_entry(win_or_key)
    local k = type(win_or_key) == "string" and (normalize_address(win_or_key) or win_or_key) or window_key(win_or_key)
    return k and state.entries[k] or nil
end

function M.is_maximized(win)
    if not win then
        return false
    end
    if tonumber(win.fullscreen) == 1 then
        return true
    end
    local e = M.get_entry(win)
    return e ~= nil and e.mode == "maximized"
end

function M.is_managed(win)
    if not win then
        return false
    end
    return tonumber(win.fullscreen) == 1 or M.get_entry(win) ~= nil
end

function M.restore_geometry_for(win)
    local k = window_key(win)
    local e = k and state.entries[k] or nil
    if e and e.restore then
        return e.restore
    end
    if win and win.floating and (tonumber(win.fullscreen) or 0) == 0 then
        local r = win_rect(win)
        if r then
            return r
        end
    end
    return k and state.last_free[k] or nil
end

local function apply_geometry(win, r)
    hl.dispatch(hl.dsp.window.resize({
        x        = r.w,
        y        = r.h,
        relative = false,
        window   = win,
    }))
    hl.dispatch(hl.dsp.window.move({
        x        = r.x,
        y        = r.y,
        relative = false,
        window   = win,
    }))
end

local function set_maximized(win, on)
    if not win or not hl.dispatch or not (hl.dsp and hl.dsp.window) then
        return
    end
    local cur_fs = tonumber(win.fullscreen) or 0
    if on then
        if cur_fs == 1 then
            return
        end
        if hl.dsp.window.fullscreen then
            hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = win }))
        end
    else
        if cur_fs ~= 1 and cur_fs ~= 2 then
            return
        end
        if hl.dsp.window.fullscreen_state then
            hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = win }))
        elseif hl.dsp.window.fullscreen then
            hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = win }))
        end
    end
end

local function ensure_floating(win)
    set_maximized(win, false)
    if not win.floating then
        hl.dispatch(hl.dsp.window.float({ action = "on", window = win }))
    end
end

local function move_window_to_monitor_if_needed(win, mon_rect)
    if not win or not mon_rect or not mon_rect.monitor then
        return
    end
    if win.monitor and win.monitor.name == mon_rect.name then
        return
    end
    local target_ws = mon_rect.monitor.active_workspace
    if target_ws then
        local ws_sel = target_ws.addressable_name or target_ws.id or target_ws.name
        if ws_sel then
            hl.dispatch(hl.dsp.window.move({
                window    = win,
                workspace = ws_sel,
                follow    = true,
            }))
        end
    end
end

local function set_snapped_tag(win, on)
    if not win or not (hl.dispatch and hl.dsp and hl.dsp.window and hl.dsp.window.tag) then
        return
    end
    hl.dispatch(hl.dsp.window.tag({
        tag    = on and "+muda-snapped" or "-muda-snapped",
        window = win,
    }))
end

function M.snap_zone_to_window(zone, target, mon_override)
    local win = resolve_window(target)
    if not win or win.mapped == false then
        return false
    end
    local k = window_key(win)
    if not k then
        return false
    end

    local mon_obj = mon_override
        or win.monitor
        or (hl.get_active_monitor and hl.get_active_monitor())
        or nil
    local mon_rect = mon_obj and (mon_obj.w and mon_obj or M.monitor_rect(mon_obj)) or nil
    if not mon_rect then
        return false
    end

    local area = M.usable_area(mon_rect, state.gap, M.titlebar_inset_for(win))
    local rect = M.zone_rect(zone, area, state.gap)
    if not rect then
        return false
    end

    local prev_entry = state.entries[k]
    local from_snapped = prev_entry ~= nil and prev_entry.mode == "snapped"
    local restore = M.restore_geometry_for(win)

    if zone == "maximize" then
        if not win.floating then
            hl.dispatch(hl.dsp.window.float({ action = "on", window = win }))
        end
        move_window_to_monitor_if_needed(win, mon_rect)
        set_snapped_tag(win, false)
        set_maximized(win, true)
    else
        ensure_floating(win)
        move_window_to_monitor_if_needed(win, mon_rect)
        apply_geometry(win, rect)
        set_snapped_tag(win, true)
    end

    state.entries[k] = {
        mode         = zone == "maximize" and "maximized" or "snapped",
        zone         = zone,
        target       = rect,
        restore      = restore,
        from_snapped = from_snapped,
        monitor      = mon_rect.name,
        workspace    = win.workspace and (win.workspace.addressable_name or win.workspace.name or tostring(win.workspace.id)) or "",
    }
    return true
end

-- ── Snap Assist: the other windows for the free part ─────────

-- New: searched upstream/ (end4, caelestia, glyph-rice, pieces) for a snap assist, there is none.
local LAYOUTS = {
    { "left", "right" },
    { "top", "bottom" },
    { "left-65", "right-35" },
    { "top-65", "bottom-35" },
    { "third-left", "third-center", "third-right" },
    { "vthird-top", "vthird-middle", "vthird-bottom" },
    { "quarter-25-left", "center-50", "quarter-25-right" },
    { "top-left", "top-right", "bottom-left", "bottom-right" },
    { "left", "top-right", "bottom-right" },
    { "right", "top-left", "bottom-left" },
    { "top", "bottom-left", "bottom-right" },
    { "bottom", "top-left", "top-right" },
}
local FOLLOWS_POINTER = 1 -- FOCUS_REASON_FFM
local PRESSED = 1

-- How much of `r` lies under one of `rects`
local function covered(r, rects)
    local most = 0
    for _, by in ipairs(rects) do
        local w = math.min(r.x + r.w, by.x + by.w) - math.max(r.x, by.x)
        local h = math.min(r.y + r.h, by.y + by.h) - math.max(r.y, by.y)
        most = math.max(most, math.max(0, w) * math.max(0, h) / (r.w * r.h))
    end
    return most
end

-- The free zones beside `zone`, from the layout that leaves the most room
function M.free_zones(zone, area, gap, taken)
    local best, room = {}, 0
    for _, layout in ipairs(LAYOUTS) do
        local free, size, has = {}, 0, false
        for _, z in ipairs(layout) do
            local r = M.zone_rect(z, area, gap)
            has = has or z == zone
            if z ~= zone and covered(r, taken) <= 0.25 then
                free[#free + 1] = z
                size = size + r.w * r.h
            end
        end
        if has and size > room * 1.02 then
            best, room = free, size
        end
    end
    return best
end

local function assist_for(win)
    local key = window_key(win)
    local entry = key and state.entries[key]
    local mon = win and win.monitor
    local ws = mon and mon.active_workspace
    if not (state.enabled and state.snap and state.assist and entry and entry.mode == "snapped" and ws)
        or not win.workspace or win.workspace.id ~= ws.id then
        return nil
    end
    local wins = {}
    for _, other in ipairs(hl.get_windows() or {}) do
        if window_key(other) ~= key and other.mapped ~= false and not other.hidden and not other.pinned
            and other.workspace and other.workspace.id == ws.id then
            wins[#wins + 1] = other
        end
    end
    table.sort(wins, function(a, b) return (a.focus_history_id or 0) < (b.focus_history_id or 0) end)

    local above, taken, others = { entry.target }, { entry.target }, {}
    for _, other in ipairs(wins) do
        local e = state.entries[window_key(other)]
        if e and e.mode == "snapped" and covered(e.target, above) <= 0.5 then
            taken[#taken + 1] = e.target
        else
            others[#others + 1] = window_key(other)
        end
        above[#above + 1] = win_rect(other)
    end
    local mon_rect = M.monitor_rect(mon)
    local area = M.usable_area(mon_rect, state.gap, 0)
    local zone = #others > 0 and M.free_zones(entry.zone, area, state.gap, taken)[1]
    return zone and { key = key, zone = zone, rect = M.zone_rect(zone, area, state.gap), mon = mon_rect, others = others }
end

local function offer(win)
    local before = state.offer
    state.offer = assist_for(win)
    local o = state.offer
    if o then
        emit_event("muda-snap>>assist>>" .. table.concat({
            o.mon.name, o.rect.x - o.mon.x, o.rect.y - o.mon.y, o.rect.w, o.rect.h, table.concat(o.others, ","),
        }, ","))
    elseif before then
        emit_event("muda-snap>>assist>>clear")
    end
end

function M.end_assist()
    offer(nil)
end

-- Snapped by the user: the free part offers the other windows
function M.snap_by_user(zone, target, mon_override)
    local win = resolve_window(target)
    local done = M.snap_zone_to_window(zone, win, mon_override)
    offer(done and win or nil)
    return done
end

function M.pick(target)
    local o, win = state.offer, resolve_window(target)
    if not o or not win then
        return false
    end
    hl.dispatch(hl.dsp.focus({ window = win }))
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = win }))
    return M.snap_by_user(o.zone, win, o.mon)
end

function M.restore(target)
    local win = resolve_window(target)
    if not win then
        return false
    end
    local k = window_key(win)
    local e = k and state.entries[k] or nil
    local was_fs = tonumber(win.fullscreen) == 1

    if state.offer and state.offer.key == k then
        M.end_assist()
    end
    if was_fs then
        set_maximized(win, false)
        if not e then
            return true
        end
    elseif not e then
        return false
    end

    local mon_obj = win.monitor or (hl.get_active_monitor and hl.get_active_monitor()) or nil
    local mon_rect = mon_obj and M.monitor_rect(mon_obj) or nil
    local area = mon_rect and M.usable_area(mon_rect, 0, M.titlebar_inset_for(win)) or nil

    local r = nil
    if area then
        local sz = M.restore_size(e.restore, area)
        if e.restore and e.restore.w and e.restore.w > 0 then
            r = M.clamp_into(make_rect(e.restore.x, e.restore.y, sz.w, sz.h), area)
        else
            r = make_rect(area.x + (area.w - sz.w) / 2, area.y + (area.h - sz.h) / 2, sz.w, sz.h)
        end
    elseif e.restore then
        r = e.restore
    end

    state.entries[k] = nil
    set_snapped_tag(win, false)
    if r and (not was_fs or e.from_snapped) then
        ensure_floating(win)
        apply_geometry(win, r)
        state.last_free[k] = r
        if state.on_free_move then
            state.on_free_move(win, r)
        end
    end
    return true
end

function M.toggle_maximize(target)
    local win = resolve_window(target)
    if not win then
        return false
    end
    if M.is_maximized(win) then
        return M.restore(win)
    end
    return M.snap_zone_to_window("maximize", win)
end

-- Windows 11 Super+Arrow state machine.
local function step(direction, win)
    if not win or win.mapped == false then
        return false
    end
    local e = M.get_entry(win)
    local zone = (tonumber(win.fullscreen) == 1) and "maximize" or (e and e.zone or "")
    local mon_rect = win.monitor and M.monitor_rect(win.monitor) or nil
    local monitors = all_monitor_rects()

    if not state.snap then
        -- Up and down still maximize, restore and minimize
        if direction == "left" or direction == "right" then
            return false
        end
        zone = zone == "maximize" and zone or ""
    end

    if direction == "left" then
        if zone == "right" then
            return M.restore(win)
        elseif zone == "top-right" then
            return M.snap_zone_to_window("top-left", win)
        elseif zone == "bottom-right" then
            return M.snap_zone_to_window("bottom-left", win)
        elseif zone == "left" or zone == "top-left" or zone == "bottom-left" then
            local adj = mon_rect and M.adjacent_monitor(mon_rect, "left", monitors) or nil
            if adj then
                return M.snap_zone_to_window("right", win, adj)
            end
            return M.snap_zone_to_window("left", win)
        else
            return M.snap_zone_to_window("left", win)
        end
    elseif direction == "right" then
        if zone == "left" then
            return M.restore(win)
        elseif zone == "top-left" then
            return M.snap_zone_to_window("top-right", win)
        elseif zone == "bottom-left" then
            return M.snap_zone_to_window("bottom-right", win)
        elseif zone == "right" or zone == "top-right" or zone == "bottom-right" then
            local adj = mon_rect and M.adjacent_monitor(mon_rect, "right", monitors) or nil
            if adj then
                return M.snap_zone_to_window("left", win, adj)
            end
            return M.snap_zone_to_window("right", win)
        else
            return M.snap_zone_to_window("right", win)
        end
    elseif direction == "up" then
        if zone == "maximize" then
            return true
        elseif zone == "left" then
            return M.snap_zone_to_window("top-left", win)
        elseif zone == "right" then
            return M.snap_zone_to_window("top-right", win)
        elseif zone == "bottom-left" then
            return M.snap_zone_to_window("left", win)
        elseif zone == "bottom-right" then
            return M.snap_zone_to_window("right", win)
        elseif zone == "bottom" then
            return M.restore(win)
        else
            return M.snap_zone_to_window("maximize", win)
        end
    elseif direction == "down" then
        if zone == "maximize" then
            return M.restore(win)
        elseif zone == "top-left" then
            return M.snap_zone_to_window("left", win)
        elseif zone == "top-right" then
            return M.snap_zone_to_window("right", win)
        elseif zone == "left" then
            return M.snap_zone_to_window("bottom-left", win)
        elseif zone == "right" then
            return M.snap_zone_to_window("bottom-right", win)
        elseif zone == "top" then
            return M.restore(win)
        else
            return minimize.minimize(win)
        end
    end
    return false
end

function M.arrow(direction, target)
    local win = resolve_window(target)
    local done = step(direction, win)
    offer(done and win or nil)
    return done
end

-- ── Zero-Idle-Wakeup Drag & Double-Click Handling ─────────────

local function cursor_pos()
    local c = hl.get_cursor_pos and read_vec2(hl.get_cursor_pos()) or nil
    if not c then
        return nil
    end
    return { x = round(c.x), y = round(c.y) }
end

local function is_on_hyprbars_title(win, pos)
    if not win or not pos then
        return false
    end
    local bar_h = M.titlebar_inset_for(win)
    if bar_h <= 0 then
        return false
    end
    local at = read_vec2(win.at)
    local sz = read_vec2(win.size)
    if not at or not sz or sz.x <= 0 then
        return false
    end
    -- Exclude right-side close/max/min button strip so clicking buttons never double-toggles.
    local max_x = at.x + math.max(0, sz.x - TITLEBAR_BTN_W)
    return pos.x >= at.x and pos.x < max_x and pos.y >= at.y - bar_h and pos.y < at.y
end

local function hyprbars_handles_double_click()
    if not has_hyprbars() or not hl.get_config then
        return false
    end
    local val = hl.get_config("plugin.hyprbars.on_double_click")
    return type(val) == "string" and val ~= ""
end

local function clear_click_window()
    state.last_click = nil
    if state.click_timer and state.click_timer.set_enabled then
        pcall(state.click_timer.set_enabled, state.click_timer, false)
    end
end

local function arm_click_window(click)
    clear_click_window()
    state.last_click = click
    if hl.timer then
        state.click_timer = hl.timer(function()
            state.last_click = nil
        end, { timeout = DOUBLE_CLICK_MS, type = "oneshot" })
    end
end

local function stop_drag_timer()
    if state.timer and state.timer.set_enabled then
        pcall(state.timer.set_enabled, state.timer, false)
    end
end

local function start_drag_timer()
    if not hl.timer then
        return
    end
    if not state.timer then
        state.timer = hl.timer(function()
            M._on_drag_tick()
        end, { timeout = 16, type = "repeat" })
    elseif state.timer.set_enabled then
        pcall(state.timer.set_enabled, state.timer, true)
    end
end

function M._on_button_press(win_override)
    if not state.enabled then
        return
    end
    local pos = cursor_pos()
    if state.offer then
        if pos and M.contains(state.offer.rect, pos.x, pos.y) then
            return
        end
        M.end_assist()
    end
    state.button_down = true
    local win = (win_override ~= nil and resolve_window(win_override))
        or (pos and minimize.window_at_cursor and minimize.window_at_cursor(state.titlebar_height))
        or (hl.get_active_window and hl.get_active_window())
        or nil
    local k = window_key(win)
    local r = win_rect(win)

    -- Detect double-click on SSD/hyprbars title bar only when hyprbars itself
    -- does not already bind plugin.hyprbars.on_double_click. Uses a real-time
    -- oneshot hl.timer (never os.clock() CPU time).
    if win and k and pos and is_on_hyprbars_title(win, pos) and not hyprbars_handles_double_click() then
        local prev = state.last_click
        if prev and prev.key == k
            and math.abs(pos.x - prev.x) <= DOUBLE_CLICK_PX
            and math.abs(pos.y - prev.y) <= DOUBLE_CLICK_PX then
            clear_click_window()
            state.drag = nil
            M.toggle_maximize(win)
            return
        end
        arm_click_window({ key = k, x = pos.x, y = pos.y })
    else
        clear_click_window()
    end

    if win and k and r and pos then
        state.drag = {
            key           = k,
            win           = win,
            press_pos     = pos,
            down_rect     = r,
            start_rect    = r,
            full          = tonumber(win.fullscreen) == 1 and is_on_hyprbars_title(win, pos),
            active        = false,
            resizing      = false,
            resize_nbs    = nil,
            taken_over    = false,
            zone          = "",
            zone_rect     = nil,
            zone_mon      = nil,
            restore_rect  = M.restore_geometry_for(win),
        }
        start_drag_timer()
    else
        state.drag = nil
    end
end

function M._on_drag_tick()
    if not state.enabled or not state.button_down or not state.drag then
        stop_drag_timer()
        return
    end

    local d = state.drag
    local win = resolve_window(d.key) or d.win
    if not win or win.mapped == false then
        M.clear_preview()
        emit_layouts("clear")
        state.drag = nil
        stop_drag_timer()
        return
    end
    local pos = cursor_pos()
    local cur = win_rect(win)
    if not pos or not cur then
        return
    end

    local dx = math.abs(cur.x - d.down_rect.x)
    local dy = math.abs(cur.y - d.down_rect.y)
    local dw = math.abs(cur.w - d.down_rect.w)
    local dh = math.abs(cur.h - d.down_rect.h)

    -- Shared-border resize of snapped neighbours (uses follow_edge).
    -- When extend_border_grab_area spans the small gap between two snapped
    -- windows, Hyprland may resize the neighbour instead of d.win; adopt the
    -- actually-resizing snapped window so the shared edge always stays flush.
    if not d.active and not d.resizing and dw <= 2 and dh <= 2 and dx <= 2 and dy <= 2 then
        for nk, ne in pairs(state.entries) do
            if nk ~= d.key and ne.mode == "snapped" and ne.target then
                local nwin = resolve_window(nk)
                local ncur = nwin and win_rect(nwin) or nil
                if ncur and (math.abs(ncur.w - ne.target.w) > 2 or math.abs(ncur.h - ne.target.h) > 2) then
                    d.key = nk
                    d.win = nwin
                    d.down_rect = ne.target
                    d.start_rect = ne.target
                    win = nwin
                    cur = ncur
                    dw = math.abs(cur.w - d.down_rect.w)
                    dh = math.abs(cur.h - d.down_rect.h)
                    break
                end
            end
        end
    end

    local moved_x, moved_y = pos.x - d.press_pos.x, pos.y - d.press_pos.y
    local cursor_moved = math.sqrt(moved_x * moved_x + moved_y * moved_y)
    -- At the first movement Hyprland makes a maximized window small by itself and puts its middle under the pointer
    local pulled = d.full and tonumber(win.fullscreen) ~= 1 and cursor_moved >= DRAG_THRESHOLD

    if not d.active and not pulled and (dw > 2 or dh > 2) then
        local own_entry = state.entries[d.key]
        if own_entry and own_entry.mode == "snapped" then
            if not d.resizing then
                d.resizing = true
                d.resize_nbs = {}
                for nk, ne in pairs(state.resize_together and state.entries or {}) do
                    if nk ~= d.key and ne.mode == "snapped"
                        and ne.monitor == own_entry.monitor
                        and ne.workspace == own_entry.workspace then
                        local nwin = resolve_window(nk)
                        if nwin and nwin.mapped ~= false then
                            d.resize_nbs[#d.resize_nbs + 1] = {
                                key   = nk,
                                win   = nwin,
                                start = ne.target,
                            }
                        end
                    end
                end
            end
            for _, nb in ipairs(d.resize_nbs or {}) do
                local next_r = M.follow_edge(d.down_rect, cur, nb.start, state.gap)
                if next_r then
                    nb.latest = next_r
                    apply_geometry(nb.win, next_r)
                end
            end
        end
        return
    end

    if not d.active then
        local is_move = (dx >= 2 or dy >= 2) and dw <= 2 and dh <= 2
        local managed_pull = M.is_managed(win) and cursor_moved >= DRAG_THRESHOLD
            and (dx >= 2 or dy >= 2 or is_on_hyprbars_title(win, d.press_pos))

        if not is_move and not managed_pull and not pulled then
            return
        end

        d.active = true
        d.win = win

        -- Dragging a maximized or snapped window restores its pre-snap size
        -- under the cursor (adapted from Mouse-First DragController.qml).
        if pulled or M.is_managed(win) then
            local monitors = all_monitor_rects()
            local mon_rect = M.monitor_at(monitors, pos.x, pos.y) or (win.monitor and M.monitor_rect(win.monitor))
            if mon_rect then
                local bar_h = M.titlebar_inset_for(win)
                local area = M.usable_area(mon_rect, 0, bar_h)
                local sz = M.restore_size(pulled and cur or d.restore_rect, area)
                local grab_ratio_x = (d.press_pos.x - d.down_rect.x) / math.max(1, d.down_rect.w)
                local grab_offset_y = clamp(d.press_pos.y - d.down_rect.y, -bar_h, 32)
                local restored = M.restore_under_cursor(sz, pos, grab_ratio_x, grab_offset_y, area)

                if hl.dsp and hl.dsp.window and hl.dsp.window.drag then
                    hl.dispatch(hl.dsp.window.drag())
                end
                ensure_floating(win)
                state.entries[d.key] = nil
                set_snapped_tag(win, false)
                apply_geometry(win, restored)

                d.taken_over = true
                d.start_rect = restored
                d.press_pos = pos
                cur = restored
            end
        end
    end

    if d.taken_over then
        local nx = d.start_rect.x + (pos.x - d.press_pos.x)
        local ny = d.start_rect.y + (pos.y - d.press_pos.y)
        cur = make_rect(nx, ny, d.start_rect.w, d.start_rect.h)
        hl.dispatch(hl.dsp.window.move({
            x        = cur.x,
            y        = cur.y,
            relative = false,
            window   = win,
        }))
    end

    local monitors = all_monitor_rects()
    local mon_rect = M.monitor_at(monitors, pos.x, pos.y)
    if not mon_rect then
        M.clear_preview()
        emit_layouts("clear")
        d.zone = ""
        d.zone_rect = nil
        d.zone_mon = nil
        return
    end

    local area = M.usable_area(mon_rect, state.gap, M.titlebar_inset_for(win))
    local preview_area = M.usable_area(mon_rect, state.gap, 0)
    local z = M.snap_zone(cur, area, mon_rect, pos, monitors)
    if not state.snap and z ~= "maximize" then
        z = ""
    end
    local zr = z ~= "" and M.zone_rect(z, area, state.gap) or nil
    local pr = z ~= "" and M.zone_rect(z, preview_area, state.gap) or nil
    d.zone = z
    d.zone_rect = zr
    d.zone_mon = zr and mon_rect or nil
    emit_preview(d.zone_mon, z, pr)
    offer_layouts(mon_rect, pos, d.key)
end

function M._on_button_release()
    stop_drag_timer()
    if not state.enabled then
        state.button_down = false
        state.drag = nil
        return
    end

    state.button_down = false
    local d = state.drag
    state.drag = nil
    M.clear_preview()
    if state.last_layouts ~= "clear" then
        emit_layouts(d and d.active and d.zone == "" and "drop" or "clear")
        state.last_layouts = "clear"
    end

    if not d then
        return
    end

    if d.resizing then
        local win = resolve_window(d.key) or d.win
        local cur = win and win_rect(win) or nil
        if cur and state.entries[d.key] then
            state.entries[d.key].target = cur
        end
        for _, nb in ipairs(d.resize_nbs or {}) do
            if nb.latest and state.entries[nb.key] then
                state.entries[nb.key].target = nb.latest
            end
        end
        return
    end

    if not d.active then
        return
    end

    local win = resolve_window(d.key) or d.win
    if not win or win.mapped == false then
        return
    end

    if d.zone ~= "" and d.zone_rect and d.zone_mon then
        M.snap_by_user(d.zone, win, d.zone_mon)
        return
    end

    -- Released free: keep window on the monitor under the cursor and clamp so
    -- its top edge is never stranded above the workarea or spanning two screens.
    local cur = win_rect(win)
    local pos = cursor_pos()
    if cur then
        local monitors = all_monitor_rects()
        local mon_rect = (pos and M.monitor_at(monitors, pos.x, pos.y))
            or (win.monitor and M.monitor_rect(win.monitor))
        if mon_rect then
            move_window_to_monitor_if_needed(win, mon_rect)
            local area = M.usable_area(mon_rect, 0, M.titlebar_inset_for(win))
            if area then
                local clamped = M.clamp_into(cur, area)
                if not M.rects_match(cur, clamped, 1) then
                    apply_geometry(win, clamped)
                    cur = clamped
                end
            end
        end
        state.last_free[d.key] = cur
        if state.on_free_move then
            state.on_free_move(win, cur)
        end
    end
end

-- Install non-consuming mouse:272 press/release binds ONCE per Lua state.
-- Never calls methods on HL.Keybind handles (avoids Hyprland 0.56+ crash
-- documented in Mouse-First/src/lua/mousefirst.lua:88-94); gated by state.enabled.
local function install_button_binds()
    if state.binds_installed or not hl.bind then
        return
    end
    state.binds_installed = true
    pcall(hl.bind, "mouse:272", function()
        M._on_button_press()
    end, {
        non_consuming = true,
        transparent   = true,
        ignore_mods   = true,
        description   = "muda snap: track left button press",
    })
    pcall(hl.bind, "mouse:272", function()
        M._on_button_release()
    end, {
        non_consuming = true,
        transparent   = true,
        ignore_mods   = true,
        release       = true,
        description   = "muda snap: track left button release",
    })
end

function M.set_free_move_hook(cb)
    state.on_free_move = cb
end

function M.forget(win)
    local k = window_key(win)
    if not k then
        return
    end
    state.entries[k] = nil
    state.last_free[k] = nil
end

-- What the user chose in Settings > Multitasking (shell/profiles/services/multitasking.qml writes it)
function M.read_options()
    local base = os.getenv("XDG_STATE_HOME")
    if not base or base == "" then
        base = (os.getenv("HOME") or "") .. "/.local/state"
    end
    local chosen = {}
    local file = io.open(base .. "/muda/multitasking.json", "r")
    if file then
        local ok, read = pcall(json.decode, file:read("*a") or "")
        file:close()
        chosen = ok and type(read) == "table" and read or {}
    end
    state.snap            = chosen.snap ~= false
    state.top_maximizes   = chosen.snapTop ~= false
    state.resize_together = chosen.snapResize ~= false
    state.assist          = chosen.snapAssist ~= false
end

function M.enable(ctx, opts)
    M.read_options()
    if opts then
        if type(opts.gap) == "number" then
            state.gap = opts.gap
        end
        if type(opts.titlebar_height) == "number" then
            state.titlebar_height = opts.titlebar_height
        end
        if opts.top_maximizes ~= nil then
            state.top_maximizes = opts.top_maximizes and true or false
        end
    end

    state.enabled = true
    install_button_binds()

    -- Optional hook provided by patched hyprbars when it cancels mouse:272 on
    -- titlebar drags and top-edge resizes; harmless no-op when plugin/hook absent.
    local hb = hl.plugin and hl.plugin.hyprbars
    if hb and type(hb.set_drag_hook) == "function" then
        pcall(hb.set_drag_hook, function(phase, win)
            if phase == "press" then
                M._on_button_press(win)
            elseif phase == "release" then
                M._on_button_release()
            end
        end)
    end

    local on_fn = (ctx and ctx.on) or hl.on
    if on_fn then
        local sub1 = on_fn("window.close", function(win)
            M.forget(win)
            local o = state.offer
            if o then
                local key = window_key(win)
                offer(key ~= o.key and resolve_window(o.key) or nil)
            end
        end)
        local sub2 = on_fn("window.active", function(win, reason)
            if state.offer and win and reason ~= FOLLOWS_POINTER and window_key(win) ~= state.offer.key then
                M.end_assist()
            end
            if not win or not win.floating or (tonumber(win.fullscreen) or 0) ~= 0 or M.get_entry(win) ~= nil then
                return
            end
            local k = window_key(win)
            local r = win_rect(win)
            if k and r then
                state.last_free[k] = r
            end
        end)
        local sub3 = on_fn("window.fullscreen", function(win, fs)
            if not win or fs == true or (tonumber(fs) or 0) ~= 0 then
                return
            end
            local k = window_key(win)
            local e = k and state.entries[k] or nil
            if e and e.mode == "maximized" then
                state.entries[k] = nil
                if e.from_snapped and e.restore then
                    local mon_obj = win.monitor or (hl.get_active_monitor and hl.get_active_monitor()) or nil
                    local mon_rect = mon_obj and M.monitor_rect(mon_obj) or nil
                    local area = mon_rect and M.usable_area(mon_rect, 0, M.titlebar_inset_for(win)) or nil
                    local r = e.restore
                    if area then
                        local sz = M.restore_size(e.restore, area)
                        r = M.clamp_into(make_rect(e.restore.x, e.restore.y, sz.w, sz.h), area)
                    end
                    apply_geometry(win, r)
                    state.last_free[k] = r
                end
            end
        end)
        local sub4 = on_fn("input.keyboard.key", function(_, _, how)
            if state.offer and how == PRESSED then
                M.end_assist()
            end
        end)
        local sub5 = on_fn("workspace.active", function()
            if state.offer then
                M.end_assist()
            end
        end)
        if not (ctx and ctx.on) then
            if sub4 then state.subscriptions[#state.subscriptions + 1] = sub4 end
            if sub5 then state.subscriptions[#state.subscriptions + 1] = sub5 end
            if sub1 then state.subscriptions[#state.subscriptions + 1] = sub1 end
            if sub2 then state.subscriptions[#state.subscriptions + 1] = sub2 end
            if sub3 then state.subscriptions[#state.subscriptions + 1] = sub3 end
        end
    end
end

function M.disable()
    M.end_assist()
    state.enabled = false
    state.button_down = false
    state.drag = nil
    clear_click_window()
    stop_drag_timer()
    M.clear_preview()
    local hb = hl.plugin and hl.plugin.hyprbars
    if hb and type(hb.set_drag_hook) == "function" then
        pcall(hb.set_drag_hook, nil)
    end
    for k in pairs(state.entries) do
        local win = resolve_window(k)
        if win then
            set_snapped_tag(win, false)
        end
    end
    state.entries = {}
    for _, sub in ipairs(state.subscriptions) do
        if sub and sub.remove then
            pcall(sub.remove, sub)
        end
    end
    state.subscriptions = {}
end

function M.is_enabled()
    return state.enabled
end

-- Helper for unit tests to reset module state cleanly.
function M._reset_for_test()
    M.disable()
    state.entries          = {}
    state.last_free        = {}
    state.binds_installed  = false
    state.timer            = nil
    state.click_timer      = nil
    state.gap              = DEFAULT_GAP
    state.titlebar_height  = DEFAULT_TITLEBAR
    state.top_maximizes    = true
    state.last_preview_key = ""
    state.on_free_move     = nil
end

return M
