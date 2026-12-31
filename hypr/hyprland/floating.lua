-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Windows-style floating placement, per-app last-position memory, single-screen
-- clamping, and Super+D show-desktop toggle for Hyprland (active only while the
-- `windows` profile is enabled).
--
-- Float window-rule lifecycle and fit_inside clamping adapted from Mouse-First
-- (src/lua/mousefirst.lua, src/js/geometry.js, MIT).
-- Show-desktop toggle semantics adapted from OmaFloat (profile/desktop.py, MIT).

local json = require("utils.json")
local snap = require("hyprland.snap")

local M = {}

local DESKTOP_SPECIAL_WS = "special:muda-desktop"
local PROFILE_FLOAT_TAG  = "muda-profile-floated"
local CASCADE_STEP       = 28
local OVERSIZE_RATIO     = 0.90
local SCHEMA_VERSION     = 1
local BAR_ARRANGED_MS    = 50
local SETTLING_MS        = 10000

local BASE_FLOAT_TAGS = {
    ["float"]       = true,
    ["float_50_60"] = true,
    ["float_60_70"] = true,
    ["float_70_80"] = true,
}

local state = {
    enabled            = false,
    float_rule         = nil,
    subscriptions      = {},
    positions          = {},    -- app_key -> { x_rel, y_rel, w, h, monitor }
    desktop_parked     = {},    -- list of { key, workspace, monitor, was_active }
    floated_by_profile = {},    -- window_key -> true (persisted across reload)
    placed_pos         = {},    -- window_key -> { x, y, ws } for rapid sibling opens
    left               = nil,
    settling           = nil,
    foreign_version    = false, -- true when disk file has unknown/newer schema; never overwrite
    dirty              = false,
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

local function app_key(win)
    if not win then
        return nil
    end
    local cls = win.initial_class or win.class
    if type(cls) ~= "string" or cls == "" then
        return nil
    end
    return cls:lower()
end

local function state_file_path()
    local override = os.getenv("MUDA_FLOATING_STATE")
    if override and override ~= "" then
        return override
    end
    if type(_G.MUDA_FLOATING_STATE) == "string" and _G.MUDA_FLOATING_STATE ~= "" then
        return _G.MUDA_FLOATING_STATE
    end
    local xdg = os.getenv("XDG_STATE_HOME")
    local home = os.getenv("HOME")
    if xdg and xdg ~= "" then
        return xdg .. "/muda/window-positions.json"
    end
    if home and home ~= "" then
        return home .. "/.local/state/muda/window-positions.json"
    end
    return nil
end

local function desktop_state_path()
    local override = os.getenv("MUDA_DESKTOP_STATE")
    if override and override ~= "" then
        return override
    end
    if type(_G.MUDA_DESKTOP_STATE) == "string" and _G.MUDA_DESKTOP_STATE ~= "" then
        return _G.MUDA_DESKTOP_STATE
    end
    local runtime_dir = os.getenv("XDG_RUNTIME_DIR")
    local his         = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
    if runtime_dir and runtime_dir ~= "" then
        if his and his ~= "" then
            return runtime_dir .. "/hypr/" .. his .. "/muda-desktop.json"
        end
        return runtime_dir .. "/muda-desktop.json"
    end
    return "/tmp/muda-desktop.json"
end

local function ensure_parent_dir(path)
    local dir = type(path) == "string" and path:match("^(.+)/[^/]+$") or nil
    if not dir or dir == "" then
        return
    end
    local quoted = "'" .. dir:gsub("'", "'\\''") .. "'"
    os.execute("mkdir -p " .. quoted)
end

local function write_json_atomic(path, payload)
    if not path then
        return false
    end
    local ok, encoded = pcall(json.encode, payload)
    if not ok then
        return false
    end
    local tmp = path .. ".tmp"
    local f = io.open(tmp, "w")
    if not f then
        ensure_parent_dir(path)
        f = io.open(tmp, "w")
    end
    if f then
        f:write(encoded)
        f:close()
        if os.rename(tmp, path) then
            return true
        end
        os.remove(tmp)
    end
    f = io.open(path, "w")
    if not f then
        return false
    end
    f:write(encoded)
    f:close()
    return true
end

local function save_positions()
    if state.foreign_version then
        return false
    end
    local ok = write_json_atomic(state_file_path(), {
        version   = SCHEMA_VERSION,
        positions = state.positions,
    })
    if ok then
        state.dirty = false
    end
    return ok
end

local function load_positions()
    state.foreign_version = false
    local path = state_file_path()
    if not path then
        return
    end
    local f = io.open(path, "r")
    if not f then
        return
    end
    local raw = f:read("*a")
    f:close()
    if not raw or raw == "" then
        return
    end
    local ok, decoded = pcall(json.decode, raw)
    if not ok or type(decoded) ~= "table" then
        return
    end
    -- Stored format is versioned: leave newer/unknown formats untouched on disk.
    if decoded.version ~= SCHEMA_VERSION then
        if decoded.version ~= nil then
            state.foreign_version = true
        end
        return
    end
    if type(decoded.positions) ~= "table" then
        return
    end
    for k, entry in pairs(decoded.positions) do
        if type(k) == "string" and type(entry) == "table"
            and type(entry.x_rel) == "number" and type(entry.y_rel) == "number"
            and type(entry.w) == "number" and type(entry.h) == "number"
            and entry.w > 0 and entry.h > 0 then
            state.positions[k] = {
                x_rel   = round(entry.x_rel),
                y_rel   = round(entry.y_rel),
                w       = round(entry.w),
                h       = round(entry.h),
                monitor = type(entry.monitor) == "string" and entry.monitor or "",
            }
        end
    end
end

local function window_has_tag(win, want)
    if not win or type(win.tags) ~= "table" then
        return false
    end
    for _, t in ipairs(win.tags) do
        if type(t) == "string" then
            local clean = t:gsub("%*$", "")
            if clean == want then
                return true
            end
        end
    end
    return false
end

local function is_inherently_floating(win)
    if not win or type(win.tags) ~= "table" then
        return false
    end
    for _, t in ipairs(win.tags) do
        if type(t) == "string" and BASE_FLOAT_TAGS[t:gsub("%*$", "")] then
            return true
        end
    end
    return false
end

local function set_profile_float_tag(win, on)
    if not win or not (hl.dispatch and hl.dsp and hl.dsp.window and hl.dsp.window.tag) then
        return
    end
    hl.dispatch(hl.dsp.window.tag({
        tag    = (on and "+" or "-") .. PROFILE_FLOAT_TAG,
        window = win,
    }))
end

local function workspace_key(ws)
    if not ws then
        return ""
    end
    if type(ws.name) == "string" and ws.name ~= "" then
        return ws.name
    end
    if ws.id ~= nil then
        return tostring(ws.id)
    end
    return ""
end

local function read_desktop_state()
    local path = desktop_state_path()
    local f = path and io.open(path, "r") or nil
    if not f then
        return {}
    end
    local ok, decoded = pcall(json.decode, f:read("*a") or "")
    f:close()
    return ok and type(decoded) == "table" and decoded.version == SCHEMA_VERSION and decoded or {}
end

local function left_places()
    if not state.left then
        local read = read_desktop_state().left
        state.left = type(read) == "table" and read or {}
    end
    return state.left
end

local function save_desktop_state()
    local floated_list = {}
    for k in pairs(state.floated_by_profile) do
        floated_list[#floated_list + 1] = k
    end
    table.sort(floated_list)
    write_json_atomic(desktop_state_path(), {
        version = SCHEMA_VERSION,
        parked  = state.desktop_parked,
        floated = floated_list,
        left    = left_places(),
    })
end

-- A window that closes fades for some frames in that moment, and the disk may let the compositor wait: what
-- happens to a window is written a second later, once for all of them
local writer, owed = nil, {}

local function flush()
    if writer then
        writer:set_enabled(false)
        writer = nil
    end
    local now = owed
    owed = {}
    for write in pairs(now) do
        write()
    end
end

local function write_later(write)
    if not hl.timer then
        return write()
    end
    owed[write] = true
    writer = writer or hl.timer(function()
        writer = nil
        flush()
    end, { timeout = 1000, type = "oneshot" })
end

local function load_desktop_state()
    local read = read_desktop_state()
    local saved = type(read.parked) == "table" and read.parked or {}
    local saved_floated = {}
    for _, k in ipairs(type(read.floated) == "table" and read.floated or {}) do
        if type(k) == "string" and k ~= "" then
            saved_floated[k] = true
        end
    end

    -- Reconcile saved entries with live windows so config reload never strands
    -- parked windows or forgets which windows were floated under this profile.
    local by_key = {}
    local merged = {}
    for _, item in ipairs(saved) do
        if type(item) == "table" and type(item.key) == "string" and not by_key[item.key] then
            by_key[item.key] = item
        end
    end

    local live_windows = hl.get_windows and hl.get_windows() or nil
    if type(live_windows) == "table" then
        local live_by_key = {}
        local seen = {}
        for _, w in ipairs(live_windows) do
            local k = window_key(w)
            if k then
                live_by_key[k] = w
                if saved_floated[k] or window_has_tag(w, PROFILE_FLOAT_TAG) then
                    state.floated_by_profile[k] = true
                end
            end
        end
        for k in pairs(state.floated_by_profile) do
            if not live_by_key[k] then
                state.floated_by_profile[k] = nil
            end
        end
        for _, item in ipairs(saved) do
            if type(item) == "table" and type(item.key) == "string" and not seen[item.key] then
                local w = live_by_key[item.key]
                if w and w.workspace and w.workspace.name == DESKTOP_SPECIAL_WS then
                    seen[item.key] = true
                    merged[#merged + 1] = item
                end
            end
        end
        for _, w in ipairs(live_windows) do
            if w and w.workspace and w.workspace.name == DESKTOP_SPECIAL_WS then
                local k = window_key(w)
                if k and not seen[k] then
                    seen[k] = true
                    merged[#merged + 1] = {
                        key        = k,
                        workspace  = nil,
                        monitor    = w.monitor and w.monitor.name or nil,
                        was_active = false,
                    }
                end
            end
        end
        state.desktop_parked = merged
    else
        state.desktop_parked = saved
        for k in pairs(saved_floated) do
            state.floated_by_profile[k] = true
        end
    end
end

-- Clamp/fit a rect strictly inside a single monitor's usable area so a window
-- never spawns under the bar or straddles two outputs by accident.
function M.fit_single_screen(rect, area)
    if not rect or not area then
        return nil
    end
    local w = rect.w
    local h = rect.h
    local oversized = w > area.w or h > area.h
    if oversized then
        w = math.max(1, math.min(w, round(area.w * OVERSIZE_RATIO)))
        h = math.max(1, math.min(h, round(area.h * OVERSIZE_RATIO)))
        return {
            x = round(area.x + (area.w - w) / 2),
            y = round(area.y + (area.h - h) / 2),
            w = w,
            h = h,
        }
    end
    local max_x = math.max(area.x, area.x + area.w - w)
    local max_y = math.max(area.y, area.y + area.h - h)
    return {
        x = round(clamp(rect.x, area.x, max_x)),
        y = round(clamp(rect.y, area.y, max_y)),
        w = round(w),
        h = round(h),
    }
end

function M.centered_rect(w, h, area)
    local fit_w = math.max(1, math.min(round(w), area.w))
    local fit_h = math.max(1, math.min(round(h), area.h))
    return {
        x = round(area.x + (area.w - fit_w) / 2),
        y = round(area.y + (area.h - fit_h) / 2),
        w = fit_w,
        h = fit_h,
    }
end

local function spans_outside_area(at, sz, area)
    return at.x < area.x
        or at.y < area.y
        or (at.x + sz.x) > (area.x + area.w)
        or (at.y + sz.y) > (area.y + area.h)
end

local function is_origin_unplaced(at, area)
    return (math.abs(at.x) <= 2 and math.abs(at.y) <= 2)
        or (math.abs(at.x - area.x) <= 2 and math.abs(at.y - area.y) <= 2)
end

local function has_sibling_at(win, target_x, target_y)
    local my_key = window_key(win)
    local my_app = app_key(win)
    local my_ws  = workspace_key(win and win.workspace)
    if not my_app or not hl.get_windows then
        return false
    end
    for _, other in ipairs(hl.get_windows() or {}) do
        local okey = window_key(other)
        if other and okey ~= my_key and app_key(other) == my_app
            and other.mapped ~= false and other.floating then
            local ows = workspace_key(other.workspace)
            local same_ws = (my_ws == "" or ows == "" or my_ws == ows)
            if same_ws then
                local oat = read_vec2(other.at)
                if oat and math.abs(oat.x - target_x) <= 8 and math.abs(oat.y - target_y) <= 8 then
                    return true
                end
                local placed = okey and state.placed_pos[okey] or nil
                if placed and (my_ws == "" or placed.ws == "" or placed.ws == my_ws)
                    and math.abs(placed.x - target_x) <= 8 and math.abs(placed.y - target_y) <= 8 then
                    return true
                end
            end
        end
    end
    return false
end

function M.remember_position(win, rect_override)
    if not win or not state.enabled then
        return false
    end
    if not win.floating or (tonumber(win.fullscreen) or 0) ~= 0 or snap.is_managed(win) then
        return false
    end
    local akey = app_key(win)
    if not akey then
        return false
    end
    local r = rect_override
    if not r then
        local at = read_vec2(win.at)
        local sz = read_vec2(win.size)
        if not at or not sz or sz.x <= 0 or sz.y <= 0 then
            return false
        end
        r = { x = round(at.x), y = round(at.y), w = round(sz.x), h = round(sz.y) }
    end

    local mon = win.monitor or (hl.get_active_monitor and hl.get_active_monitor()) or nil
    local mon_rect = mon and snap.monitor_rect(mon) or nil
    local area = mon_rect and snap.usable_area(mon_rect, 0, snap.titlebar_inset_for(win)) or nil
    if not area then
        return false
    end

    local wkey = window_key(win)
    if wkey then
        state.placed_pos[wkey] = nil
    end

    state.positions[akey] = {
        x_rel   = round(r.x - area.x),
        y_rel   = round(r.y - area.y),
        w       = round(r.w),
        h       = round(r.h),
        monitor = mon_rect.name,
    }
    state.dirty = true
    write_later(save_positions)
    return true
end

function M.get_saved_position(cls)
    if type(cls) ~= "string" or cls == "" then
        return nil
    end
    return state.positions[cls:lower()]
end

-- Place a newly opened floating window:
-- 1. Saved last position for this app
-- 2. App's requested position if it is valid and fully inside the monitor workarea
-- 3. Centred inside the monitor workarea (never spans two screens)
-- In all cases, cascade past any open sibling of the same app on the same workspace.
function M.place_new_window(win, was_tiled)
    if not state.enabled or not win then
        return false
    end
    if win.mapped == false or (tonumber(win.fullscreen) or 0) ~= 0 or win.pinned then
        return false
    end
    if win.workspace and win.workspace.special then
        return false
    end

    local wkey = window_key(win)
    if wkey and not is_inherently_floating(win) then
        state.floated_by_profile[wkey] = true
        set_profile_float_tag(win, true)
        write_later(save_desktop_state)
    end

    local at = read_vec2(win.at)
    local sz = read_vec2(win.size)
    if not at or not sz or sz.x <= 0 or sz.y <= 0 then
        return false
    end

    local mon = win.monitor or (hl.get_active_monitor and hl.get_active_monitor()) or nil
    local mon_rect = mon and snap.monitor_rect(mon) or nil
    if not mon_rect then
        return false
    end

    local area = snap.usable_area(mon_rect, 0, snap.titlebar_inset_for(win))
    if not area then
        return false
    end

    if not win.floating then
        hl.dispatch(hl.dsp.window.float({ action = "on", window = win }))
    end

    local akey = app_key(win)
    local saved = akey and state.positions[akey] or nil
    local base = nil

    if saved then
        base = M.fit_single_screen({
            x = area.x + saved.x_rel,
            y = area.y + saved.y_rel,
            w = saved.w,
            h = saved.h,
        }, area)
    elseif not was_tiled and not is_origin_unplaced(at, area) and not spans_outside_area(at, sz, area) then
        -- App placed itself cleanly inside the monitor's usable workarea (or Hyprland
        -- centered it): keep it unless a sibling already occupies that exact spot.
        base = { x = round(at.x), y = round(at.y), w = round(sz.x), h = round(sz.y) }
    else
        -- Default: centre inside the monitor workarea, shrinking if oversized.
        local w = sz.x > area.w and round(area.w * OVERSIZE_RATIO) or round(sz.x)
        local h = sz.y > area.h and round(area.h * OVERSIZE_RATIO) or round(sz.y)
        if was_tiled then
            local size = snap.default_restore_size(area)
            w, h = size.w, size.h
        end
        base = M.centered_rect(w, h, area)
    end

    if not base then
        return false
    end

    local tx, ty = base.x, base.y
    local steps = 0
    while has_sibling_at(win, tx, ty) and steps < 12 do
        tx = tx + CASCADE_STEP
        ty = ty + CASCADE_STEP
        if tx + base.w > area.x + area.w then
            tx = area.x + CASCADE_STEP
        end
        if ty + base.h > area.y + area.h then
            ty = area.y + CASCADE_STEP
        end
        local fitted = M.fit_single_screen({ x = tx, y = ty, w = base.w, h = base.h }, area)
        tx, ty = fitted.x, fitted.y
        steps = steps + 1
    end
    local target = M.fit_single_screen({ x = tx, y = ty, w = base.w, h = base.h }, area)
    if not target then
        return false
    end

    if wkey then
        state.placed_pos[wkey] = { x = target.x, y = target.y, ws = workspace_key(win.workspace) }
    end

    if math.abs(target.w - sz.x) > 1 or math.abs(target.h - sz.y) > 1 then
        hl.dispatch(hl.dsp.window.resize({
            x        = target.w,
            y        = target.h,
            relative = false,
            window   = win,
        }))
    end
    if math.abs(target.x - at.x) > 1 or math.abs(target.y - at.y) > 1 then
        hl.dispatch(hl.dsp.window.move({
            x        = target.x,
            y        = target.y,
            relative = false,
            window   = win,
        }))
    end
    return true
end

-- ── Super+D Show Desktop (zero external processes) ────────────

local function workspace_selector(ws)
    if not ws then
        return nil
    end
    if type(ws.addressable_name) == "string" and ws.addressable_name ~= "" then
        return ws.addressable_name
    end
    if type(ws.id) == "number" and ws.id > 0 then
        return ws.id
    end
    if type(ws.name) == "string" and ws.name ~= "" then
        return "name:" .. ws.name
    end
    return nil
end

local function find_window_by_key(k)
    if not k then
        return nil
    end
    if hl.get_window then
        local w = hl.get_window("address:" .. k)
        if w then
            return w
        end
    end
    for _, w in ipairs(hl.get_windows and hl.get_windows() or {}) do
        if window_key(w) == k then
            return w
        end
    end
    return nil
end

local function has_live_parked_windows()
    for _, w in ipairs(hl.get_windows and hl.get_windows() or {}) do
        if w and w.workspace and w.workspace.name == DESKTOP_SPECIAL_WS then
            return true
        end
    end
    return false
end

function M.is_desktop_shown()
    if #state.desktop_parked > 0 then
        return true
    end
    return has_live_parked_windows()
end

local function parked_live()
    if #state.desktop_parked == 0 and has_live_parked_windows() then
        load_desktop_state()
    end
    return state.desktop_parked
end

local function is_parked(win)
    return win ~= nil and win.workspace ~= nil and win.workspace.name == DESKTOP_SPECIAL_WS
end

local function bring_back(win, item)
    local dest = require("hyprland.desktops").resolve(item.workspace)
    if not dest then
        local mon = item.monitor and hl.get_monitor and hl.get_monitor(item.monitor) or nil
        local ws = mon and mon.active_workspace or (hl.get_active_workspace and hl.get_active_workspace())
        dest = workspace_selector(ws) or 1
    end
    hl.dispatch(hl.dsp.window.move({
        window    = win,
        workspace = dest,
        follow    = false,
    }))
end

function M.restore_desktop()
    local parked = parked_live()
    if #parked == 0 then
        return false
    end
    state.desktop_parked = {}
    save_desktop_state()

    local active_to_focus = nil
    local restored_any = false
    for _, item in ipairs(parked) do
        local win = find_window_by_key(item.key)
        if is_parked(win) then
            bring_back(win, item)
            restored_any = true
            if item.was_active then
                active_to_focus = win
            end
        end
    end
    if active_to_focus then
        hl.dispatch(hl.dsp.focus({ window = active_to_focus }))
    end
    return restored_any
end

--- One window comes back while the desktop is shown, the others stay away
function M.unpark(win)
    if not is_parked(win) then
        return false
    end
    local key, own, others = window_key(win), {}, {}
    for _, item in ipairs(parked_live()) do
        if item.key == key then own = item else others[#others + 1] = item end
    end
    bring_back(win, own)
    state.desktop_parked = others
    save_desktop_state()
    return true
end

--- All windows in sight go away. With none in sight those that went come back
function M.show_desktop()
    local visible_ws = {}
    for _, m in ipairs(hl.get_monitors and hl.get_monitors() or {}) do
        if m and m.enabled ~= false and m.active_workspace then
            local sel = workspace_selector(m.active_workspace)
            if sel ~= nil then
                visible_ws[tostring(sel)] = true
            end
            if m.active_workspace.id ~= nil then
                visible_ws["id:" .. tostring(m.active_workspace.id)] = true
            end
        end
    end

    local seen = {}
    for _, win in ipairs(hl.get_windows and hl.get_windows() or {}) do
        if win and win.mapped ~= false and not win.pinned and win.workspace and not win.workspace.special then
            local sel = workspace_selector(win.workspace)
            local on_visible = (sel ~= nil and visible_ws[tostring(sel)])
                or (win.workspace.id ~= nil and visible_ws["id:" .. tostring(win.workspace.id)])
            if on_visible and window_key(win) then
                seen[#seen + 1] = { win = win, workspace = sel }
            end
        end
    end
    if #seen == 0 then
        return M.restore_desktop()
    end

    local active_key = window_key(hl.get_active_window and hl.get_active_window() or nil)
    local parked = {}
    for _, item in ipairs(parked_live()) do
        if is_parked(find_window_by_key(item.key)) then
            item.was_active = item.was_active and active_key == nil
            parked[#parked + 1] = item
        end
    end
    for _, each in ipairs(seen) do
        local key, monitor = window_key(each.win), each.win.monitor and each.win.monitor.name or nil
        hl.dispatch(hl.dsp.window.move({
            window    = each.win,
            workspace = DESKTOP_SPECIAL_WS,
            follow    = false,
        }))
        parked[#parked + 1] = {
            key        = key,
            workspace  = each.workspace,
            monitor    = monitor,
            was_active = key == active_key,
        }
    end

    state.desktop_parked = parked
    save_desktop_state()
    return true
end

-- ── Profile Lifecycle ─────────────────────────────────────────

local function area_of(win)
    local mon_rect = win.monitor and snap.monitor_rect(win.monitor) or nil
    return mon_rect and snap.usable_area(mon_rect, 0, snap.titlebar_inset_for(win)) or nil
end

function M.keep_places()
    M.restore_desktop()
    local left = {}
    for _, win in ipairs(hl.get_windows and hl.get_windows() or {}) do
        local key = window_key(win)
        local ours = key and (state.floated_by_profile[key] or window_has_tag(win, PROFILE_FLOAT_TAG) or snap.is_managed(win))
        local mon = ours and win.floating and not win.pinned and win.monitor and snap.monitor_rect(win.monitor) or nil
        local r = mon and snap.restore_geometry_for(win) or nil
        if r then
            local entry = snap.get_entry(win)
            left[key] = {
                x            = round(r.x - mon.x),
                y            = round(r.y - mon.y),
                w            = round(r.w),
                h            = round(r.h),
                zone         = entry and entry.zone or snap.is_maximized(win) and "maximize" or nil,
                from_snapped = entry and entry.from_snapped or nil,
            }
        end
    end
    state.left = left
end

local function put_back(win, was)
    local mon = win.monitor and snap.monitor_rect(win.monitor) or nil
    local area = mon and area_of(win) or nil
    if not area then
        return nil
    end
    local free = { x = mon.x + was.x, y = mon.y + was.y, w = was.w, h = was.h }
    if not snap.may_stay(free, snap.titlebar_inset_for(win), mon) then
        free = M.fit_single_screen(free, area)
    end
    snap.put_back(win, free, was.zone, was.from_snapped)
    local entry = snap.get_entry(win)
    return entry and entry.target or free
end

local function is_untouched(win, item)
    if item.was.zone == "maximize" then
        return snap.is_maximized(win)
    end
    local at, sz = read_vec2(win.at), read_vec2(win.size)
    return at ~= nil and sz ~= nil and snap.rects_match({ x = at.x, y = at.y, w = sz.x, h = sz.y }, item.put)
end

local function fit_to_new_bar()
    for key, item in pairs(state.settling or {}) do
        local win = find_window_by_key(key)
        local put = win and is_untouched(win, item) and put_back(win, item.was) or nil
        if put then
            item.put = put
        else
            state.settling[key] = nil
        end
    end
end

local function bar_may_have_changed()
    if state.settling and hl.timer then
        hl.timer(fit_to_new_bar, { timeout = BAR_ARRANGED_MS, type = "oneshot" })
    end
end

function M.settle()
    local left, settling = left_places(), {}
    for _, win in ipairs(hl.get_windows and hl.get_windows() or {}) do
        local key = window_key(win)
        local was = key and win.mapped ~= false and left[key] or nil
        if was then
            if not is_inherently_floating(win) then
                state.floated_by_profile[key] = true
                set_profile_float_tag(win, true)
            end
            local put = put_back(win, was)
            settling[key] = put and { was = was, put = put } or nil
        elseif key and not win.floating and not state.floated_by_profile[key] then
            snap.unmaximize(win)
            M.place_new_window(win, true)
        end
    end
    local active = hl.get_active_window and hl.get_active_window() or nil
    if active and active.floating then
        hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = active }))
    end
    state.left = {}
    save_desktop_state()
    if next(settling) and hl.timer then
        state.settling = settling
        hl.timer(function()
            if state.settling == settling then
                state.settling = nil
            end
        end, { timeout = SETTLING_MS, type = "oneshot" })
    end
end

function M.enable(ctx)
    state.enabled = true
    flush()
    load_positions()
    load_desktop_state()

    if ctx and ctx.add_window_rule then
        state.float_rule = ctx.add_window_rule({
            name  = "muda-profile-windows-float",
            match = { class = ".*" },
            float = true,
        }, "windows-float")
    elseif hl.window_rule then
        if state.float_rule and state.float_rule.set_enabled then
            state.float_rule:set_enabled(true)
        else
            state.float_rule = hl.window_rule({
                name  = "muda-profile-windows-float",
                match = { class = ".*" },
                float = true,
            })
        end
    end

    snap.set_free_move_hook(function(win, r)
        M.remember_position(win, r)
    end)

    local on_fn = (ctx and ctx.on) or hl.on
    if on_fn then
        local s1 = on_fn("window.open", function(win)
            M.place_new_window(win)
        end)
        local s2 = on_fn("window.close", function(win)
            M.remember_position(win)
            local k = window_key(win)
            if k then
                state.placed_pos[k] = nil
                if state.floated_by_profile[k] then
                    state.floated_by_profile[k] = nil
                    write_later(save_desktop_state)
                end
            end
        end)
        -- A reload forgets what is still owed
        local s3 = hl.timer and on_fn("config.unload", flush)
        local s4 = on_fn("layer.opened", bar_may_have_changed)
        local s5 = on_fn("layer.closed", bar_may_have_changed)
        if not (ctx and ctx.on) then
            if s4 then state.subscriptions[#state.subscriptions + 1] = s4 end
            if s5 then state.subscriptions[#state.subscriptions + 1] = s5 end
            if s3 then state.subscriptions[#state.subscriptions + 1] = s3 end
            if s1 then state.subscriptions[#state.subscriptions + 1] = s1 end
            if s2 then state.subscriptions[#state.subscriptions + 1] = s2 end
        end
    end
end

function M.disable()
    M.restore_desktop()
    state.enabled = false
    state.settling = nil
    snap.set_free_move_hook(nil)
    if state.float_rule and state.float_rule.set_enabled then
        pcall(state.float_rule.set_enabled, state.float_rule, false)
    end
    -- Also catch any live window carrying the profile-floated tag in case a
    -- reload cleared in-memory state before disable() ran.
    for _, win in ipairs(hl.get_windows and hl.get_windows() or {}) do
        local k = window_key(win)
        if k and window_has_tag(win, PROFILE_FLOAT_TAG) then
            state.floated_by_profile[k] = true
        end
    end
    for k in pairs(state.floated_by_profile) do
        local win = find_window_by_key(k)
        if win and win.mapped ~= false then
            set_profile_float_tag(win, false)
            if win.floating and not win.pinned then
                snap.unmaximize(win)
                hl.dispatch(hl.dsp.window.float({ action = "off", window = win }))
            end
        end
    end
    state.floated_by_profile = {}
    state.placed_pos = {}
    save_desktop_state()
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

function M._reset_for_test()
    M.disable()
    state.float_rule         = nil
    state.positions          = {}
    state.desktop_parked     = {}
    state.floated_by_profile = {}
    state.placed_pos         = {}
    state.left               = nil
    state.foreign_version    = false
    state.dirty              = false
end

return M
