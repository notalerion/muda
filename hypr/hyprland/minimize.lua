-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Window minimization for Hyprland using special:minimized.
-- State model (per-window map + LIFO order + persistent recovery/pruning)
-- follows upstream/pieces/inir-MinimizedWindows.qml (GPL-3.0).

local json = require("utils.json")
local fn   = require("utils.functions")

local SPECIAL_WS = "special:minimized"

local state = {
    order   = {},
    entries = {},
}

local in_transition = false

local function state_file_path()
    local override = os.getenv("MUDA_MINIMIZE_STATE")
    if override and override ~= "" then
        return override
    end

    if type(_G.MUDA_MINIMIZE_STATE) == "string" and _G.MUDA_MINIMIZE_STATE ~= "" then
        return _G.MUDA_MINIMIZE_STATE
    end

    local runtime_dir = os.getenv("XDG_RUNTIME_DIR")
    local his         = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
    if runtime_dir and runtime_dir ~= "" then
        if his and his ~= "" then
            return runtime_dir .. "/hypr/" .. his .. "/muda-minimized.json"
        end
        return runtime_dir .. "/muda-minimized.json"
    end

    return "/tmp/muda-minimized.json"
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

local function on_minimized_ws(win)
    return win ~= nil and win.workspace ~= nil and win.workspace.name == SPECIAL_WS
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

local function monitor_origin(mon)
    if not mon then
        return nil, nil
    end
    local x = mon.x
    local y = mon.y
    if type(x) ~= "number" or type(y) ~= "number" then
        local pos = read_vec2(mon.position)
        if pos then
            x = x or pos.x
            y = y or pos.y
        end
    end
    if type(x) ~= "number" or type(y) ~= "number" then
        return nil, nil
    end
    return x, y
end

local function parse_reserved(reserved)
    if type(reserved) ~= "table" and type(reserved) ~= "userdata" then
        return 0, 0, 0, 0
    end
    if reserved.left ~= nil or reserved.top ~= nil or reserved.right ~= nil or reserved.bottom ~= nil then
        return reserved.left or 0, reserved.top or 0, reserved.right or 0, reserved.bottom or 0
    end
    -- Hyprland IPC array order: [left, top, right, bottom]
    return reserved[1] or 0, reserved[2] or 0, reserved[3] or 0, reserved[4] or 0
end

local function visible_area(mon)
    local size = fn.logical_size(mon)
    if not size then
        return nil
    end

    local mx, my = monitor_origin(mon)
    mx = mx or 0
    my = my or 0

    local r_left, r_top, r_right, r_bottom = parse_reserved(mon.reserved)
    return {
        x      = mx + r_left,
        y      = my + r_top,
        width  = math.max(1, size.width - r_left - r_right),
        height = math.max(1, size.height - r_top - r_bottom),
    }
end

local function clamp(value, lo, hi)
    if hi < lo then
        return lo
    end
    if value < lo then
        return lo
    end
    if value > hi then
        return hi
    end
    return value
end

local function workspace_selector(ws)
    if not ws then
        return nil
    end
    if type(ws.addressable_name) == "string" and ws.addressable_name ~= "" then
        return ws.addressable_name
    end
    if ws.special or (type(ws.name) == "string" and ws.name:match("^special:") ~= nil) then
        return ws.name
    end
    if type(ws.id) == "number" and ws.id > 0 then
        return ws.id
    end
    if type(ws.name) == "string" and ws.name ~= "" then
        return "name:" .. ws.name
    end
    return nil
end

local function entry_workspace_selector(entry)
    if not entry then
        return nil
    end
    if type(entry.workspace_addressable) == "string" and entry.workspace_addressable ~= "" then
        return entry.workspace_addressable
    end
    if entry.workspace_special or (type(entry.workspace_name) == "string" and entry.workspace_name:match("^special:") ~= nil) then
        return entry.workspace_name
    end
    if type(entry.workspace_id) == "number" and entry.workspace_id > 0 then
        return entry.workspace_id
    end
    if type(entry.workspace_name) == "string" and entry.workspace_name ~= "" then
        return "name:" .. entry.workspace_name
    end
    return nil
end

local function save_state()
    local path = state_file_path()
    local ok, encoded = pcall(json.encode, {
        order   = state.order,
        entries = state.entries,
    })
    if not ok then
        return false
    end

    local tmp = path .. ".tmp"
    local f = io.open(tmp, "w")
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

local function set_entry(key, entry)
    state.entries[key] = entry
    local next_order = {}
    for _, k in ipairs(state.order) do
        if k ~= key then
            next_order[#next_order + 1] = k
        end
    end
    next_order[#next_order + 1] = key
    state.order = next_order
    save_state()
end

local function remove_entry(key)
    if not key then
        return false
    end

    local existed = state.entries[key] ~= nil
    state.entries[key] = nil

    local next_order = {}
    for _, k in ipairs(state.order) do
        if k ~= key then
            next_order[#next_order + 1] = k
        else
            existed = true
        end
    end
    state.order = next_order

    if existed then
        save_state()
    end
    return existed
end

local function find_monitor(name)
    if type(name) ~= "string" or name == "" then
        return nil
    end

    if hl.get_monitor then
        local mon = hl.get_monitor(name)
        if mon and mon.enabled ~= false then
            return mon
        end
    end

    local monitors = hl.get_monitors and hl.get_monitors() or {}
    for _, mon in ipairs(monitors) do
        if mon and mon.name == name and mon.enabled ~= false then
            return mon
        end
    end
    return nil
end

local function first_monitor()
    local monitors = hl.get_monitors and hl.get_monitors() or {}
    for _, mon in ipairs(monitors) do
        if mon and mon.enabled ~= false then
            return mon
        end
    end
    return nil
end

local function find_workspace(ws_target)
    if ws_target == nil then
        return nil
    end

    if hl.get_workspace then
        local ws = hl.get_workspace(ws_target)
        if ws then
            return ws
        end
    end

    local bare_name = type(ws_target) == "string" and ws_target:match("^name:(.+)$") or nil
    local num_target = tonumber(ws_target)
    local workspaces = hl.get_workspaces and hl.get_workspaces() or {}
    for _, ws in ipairs(workspaces) do
        if ws then
            if ws.addressable_name == ws_target
                or ws.id == ws_target
                or (num_target and ws.id == num_target)
                or ws.name == ws_target
                or (bare_name and ws.name == bare_name) then
                return ws
            end
        end
    end
    return nil
end

local function resolve_window_and_key(target)
    if target == nil or target == "" then
        local win = hl.get_active_window and hl.get_active_window() or nil
        return win, window_key(win)
    end

    local t = type(target)
    if t == "table" or t == "userdata" then
        return target, window_key(target)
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
                local wkey = window_key(w)
                if (norm and wkey == norm) or w.address == target or w.stable_id == target then
                    win = w
                    break
                end
            end
        end

        return win, (win and window_key(win)) or norm or target
    end

    return nil, nil
end

local function load_state()
    state.order = {}
    state.entries = {}

    local path = state_file_path()
    local f = io.open(path, "r")
    if not f then
        return
    end

    local content = f:read("*a")
    f:close()
    if not content or content == "" then
        return
    end

    local ok, decoded = pcall(json.decode, content)
    if not ok or type(decoded) ~= "table" then
        return
    end

    local raw_entries = type(decoded.entries) == "table" and decoded.entries or {}
    local raw_order   = type(decoded.order) == "table" and decoded.order or {}

    -- Build live window lookup if available so dead or unminimized windows are pruned on reload.
    local live_windows = hl.get_windows and hl.get_windows() or nil
    local live_by_key = nil
    if type(live_windows) == "table" then
        live_by_key = {}
        for _, w in ipairs(live_windows) do
            local k = window_key(w)
            if k then
                live_by_key[k] = w
            end
        end
    end

    local seen = {}
    local pruned = false

    local function accept_key(k)
        if type(k) ~= "string" or seen[k] then
            return
        end
        local entry = raw_entries[k]
        if type(entry) ~= "table" then
            pruned = true
            return
        end

        if live_by_key then
            local w = live_by_key[k]
            if not w or not on_minimized_ws(w) then
                pruned = true
                return
            end
        end

        seen[k] = true
        state.entries[k] = entry
        state.order[#state.order + 1] = k
    end

    for _, k in ipairs(raw_order) do
        accept_key(k)
    end
    for k in pairs(raw_entries) do
        accept_key(k)
    end

    if pruned then
        save_state()
    end
end

local function is_minimized(target)
    local win = resolve_window_and_key(target)
    return on_minimized_ws(win)
end

local places = {}

local function set_places(monitor_name, by_window)
    places[monitor_name] = by_window
end

local EDGE = 40
local function middle_of_the_bar(mon, size)
    local left, top, right, bottom = parse_reserved(mon.reserved)
    local most = math.max(left, top, right, bottom)
    local across, down = (size.width - EDGE) / 2, (size.height - EDGE) / 2
    if most == bottom then
        return { across, size.height - EDGE, EDGE, EDGE }
    elseif most == top then
        return { across, 0, EDGE, EDGE }
    elseif most == left then
        return { 0, down, EDGE, EDGE }
    end
    return { size.width - EDGE, down, EDGE, EDGE }
end

local function fly(way, win, key)
    local plugin = hl.plugin and hl.plugin.minimize_request
    local mon = win.monitor
    local size = fn.logical_size(mon)
    local mon_x, mon_y = monitor_origin(mon)
    if not plugin or not size or not mon_x then
        return
    end
    local box = (places[mon.name] or {})[key] or middle_of_the_bar(mon, size)
    plugin[way](key, mon_x + box[1], mon_y + box[2], box[3], box[4])
end

local function minimize(target)
    local win, key = resolve_window_and_key(target)
    if not win or not key then
        return false
    end

    if win.mapped == false then
        return false
    end

    -- Never minimize twice (authoritative check on actual workspace).
    if on_minimized_ws(win) then
        return false
    end

    local ws  = win.workspace
    local mon = win.monitor or (ws and ws.monitor) or (hl.get_active_monitor and hl.get_active_monitor()) or nil
    local floating = win.floating and true or false
    local at = floating and read_vec2(win.at) or nil
    local sz = floating and read_vec2(win.size) or nil
    local mon_x, mon_y = monitor_origin(mon)
    local mon_size = fn.logical_size(mon)

    local entry = {
        address               = key,
        stable_id             = win.stable_id,
        workspace_id          = ws and ws.id or nil,
        workspace_name        = ws and ws.name or nil,
        workspace_addressable = ws and ws.addressable_name or nil,
        workspace_special     = (ws and ws.special) and true or false,
        monitor               = mon and mon.name or nil,
        monitor_x             = mon_x,
        monitor_y             = mon_y,
        monitor_width         = mon_size and mon_size.width or nil,
        monitor_height        = mon_size and mon_size.height or nil,
        floating              = floating,
        at                    = at,
        size                  = sz,
    }

    fly("leave", win, key)
    in_transition = true
    local ok, err = pcall(function()
        hl.dispatch(hl.dsp.window.move({
            window    = win,
            workspace = SPECIAL_WS,
            follow    = false,
        }))
    end)
    in_transition = false
    if not ok then
        error(err)
    end

    -- Record state only if the compositor actually moved the window to special:minimized.
    if not on_minimized_ws(win) then
        return false
    end

    set_entry(key, entry)
    return true
end

local function monitor_unchanged(entry, mon)
    if not entry or not mon then
        return false
    end
    if entry.monitor == nil or mon.name ~= entry.monitor then
        return false
    end
    if type(entry.monitor_x) ~= "number" or type(entry.monitor_y) ~= "number"
        or type(entry.monitor_width) ~= "number" or type(entry.monitor_height) ~= "number" then
        return false
    end

    local mx, my = monitor_origin(mon)
    local sz = fn.logical_size(mon)
    if not sz or mx ~= entry.monitor_x or my ~= entry.monitor_y then
        return false
    end

    return sz.width == entry.monitor_width and sz.height == entry.monitor_height
end

local restore_last

local function restore(target)
    if target == nil or target == "" then
        return restore_last()
    end

    local win, key = resolve_window_and_key(target)
    if not win then
        if key and state.entries[key] then
            remove_entry(key)
        end
        return false
    end

    key = key or window_key(win)
    local entry = key and state.entries[key] or nil

    if not on_minimized_ws(win) then
        if key and state.entries[key] then
            remove_entry(key)
        end
        return false
    end

    local orig_mon = entry and entry.monitor and find_monitor(entry.monitor) or nil
    local target_mon = orig_mon or (hl.get_active_monitor and hl.get_active_monitor()) or first_monitor()

    local is_special_origin = entry and (
        entry.workspace_special
        or (type(entry.workspace_name) == "string" and entry.workspace_name:match("^special:") ~= nil)
        or (type(entry.workspace_addressable) == "string" and entry.workspace_addressable:match("^special:") ~= nil)
    ) or false

    local ws_target = nil
    if orig_mon and entry then
        ws_target = require("hyprland.desktops").resolve(entry_workspace_selector(entry))
    end

    if ws_target == nil then
        local active_ws = (target_mon and target_mon.active_workspace)
            or (hl.get_active_workspace and hl.get_active_workspace())
            or nil
        ws_target = workspace_selector(active_ws) or 1
    end

    local ws_existed = (find_workspace(ws_target) ~= nil)
    local moved = false

    in_transition = true
    local ok, err = pcall(function()
        hl.dispatch(hl.dsp.window.move({
            window    = win,
            workspace = ws_target,
            follow    = false,
        }))

        -- Abort without losing origin state if the compositor did not move the window.
        if on_minimized_ws(win) then
            return
        end
        moved = true

        -- Only relocate the workspace back to orig_mon when this restore recreated it.
        if orig_mon and not is_special_origin and not ws_existed then
            local ws_obj = find_workspace(ws_target)
            if ws_obj and (not ws_obj.monitor or ws_obj.monitor.name ~= orig_mon.name) then
                hl.dispatch(hl.dsp.workspace.move({
                    workspace = ws_target,
                    monitor   = orig_mon.name,
                }))
            end
        end

        local ws_obj = find_workspace(ws_target)
        local final_mon = (ws_obj and ws_obj.monitor) or win.monitor or target_mon

        if entry and entry.floating and entry.size and entry.at then
            if win.floating == false then
                hl.dispatch(hl.dsp.window.float({ action = "on", window = win }))
            end

            local target_w = math.floor(entry.size.x)
            local target_h = math.floor(entry.size.y)
            local target_x = math.floor(entry.at.x)
            local target_y = math.floor(entry.at.y)

            -- Map relative to monitor origin and clamp to visible area only when
            -- the monitor changed (name, origin, or logical size) or lacks saved
            -- dimensions; an unchanged monitor restores saved geometry untouched.
            if final_mon and not monitor_unchanged(entry, final_mon) then
                local area = visible_area(final_mon)
                if area then
                    target_w = math.max(1, math.min(target_w, area.width))
                    target_h = math.max(1, math.min(target_h, area.height))

                    local mon_x, mon_y = monitor_origin(final_mon)
                    local raw_x = target_x
                    local raw_y = target_y
                    if type(mon_x) == "number" and type(mon_y) == "number"
                        and type(entry.monitor_x) == "number" and type(entry.monitor_y) == "number" then
                        raw_x = mon_x + (target_x - entry.monitor_x)
                        raw_y = mon_y + (target_y - entry.monitor_y)
                    end

                    target_x = clamp(raw_x, area.x, area.x + area.width - target_w)
                    target_y = clamp(raw_y, area.y, area.y + area.height - target_h)
                end
            end

            hl.dispatch(hl.dsp.window.resize({
                x        = target_w,
                y        = target_h,
                relative = false,
                window   = win,
            }))
            hl.dispatch(hl.dsp.window.move({
                x        = target_x,
                y        = target_y,
                relative = false,
                window   = win,
            }))
        end

        hl.dispatch(hl.dsp.focus({ window = win }))
        fly("come", win, key)
    end)
    in_transition = false
    if not ok then
        error(err)
    end

    if not moved then
        return false
    end

    if key and state.entries[key] then
        remove_entry(key)
    end

    return true
end

restore_last = function()
    while #state.order > 0 do
        local key = state.order[#state.order]
        local win = resolve_window_and_key(key)
        if win and on_minimized_ws(win) then
            return restore(win)
        end
        remove_entry(key)
    end
    return false
end

local function prune_window(win)
    local key = window_key(win)
    if key and state.entries[key] then
        remove_entry(key)
        return
    end
    if win and win.stable_id ~= nil then
        for k, entry in pairs(state.entries) do
            if entry.stable_id == win.stable_id then
                remove_entry(k)
                return
            end
        end
    end
end

-- Resolve the window whose title bar (or body) is under the cursor so title bar
-- buttons act on their own window rather than whichever window holds focus.
local function window_at_cursor(bar_height)
    local pos = hl.get_cursor_pos and read_vec2(hl.get_cursor_pos()) or nil
    if not pos then
        return nil
    end

    local cx, cy = pos.x, pos.y
    local bar_h = (type(bar_height) == "number" and bar_height > 0) and bar_height or 0

    local mon = (hl.get_monitor_at_cursor and hl.get_monitor_at_cursor())
        or (hl.get_monitor_at and hl.get_monitor_at(cx, cy))
        or nil

    local active_special_name = mon and mon.active_special_workspace and mon.active_special_workspace.name or nil
    local active_ws_id        = mon and mon.active_workspace and mon.active_workspace.id or nil
    local active_ws_name      = mon and mon.active_workspace and mon.active_workspace.name or nil

    local function visible_on_cursor_mon(w)
        if not w or w.mapped == false or w.hidden == true or w.visible == false then
            return false
        end
        if on_minimized_ws(w) then
            return false
        end
        if mon and w.monitor and w.monitor.name ~= mon.name then
            return false
        end
        if w.pinned then
            return true
        end
        local ws = w.workspace
        if not ws then
            return true
        end
        if active_special_name and ws.name == active_special_name then
            return true
        end
        if ws.special then
            return false
        end
        if mon and (active_ws_id ~= nil or active_ws_name ~= nil) then
            return (active_ws_id ~= nil and ws.id == active_ws_id)
                or (active_ws_name ~= nil and ws.name == active_ws_name)
        end
        return ws.visible ~= false
    end

    local function is_better(cand, cur)
        if not cur then
            return true
        end
        if cand.special ~= cur.special then
            return cand.special > cur.special
        end
        if cand.layer ~= cur.layer then
            return cand.layer > cur.layer
        end
        if cand.exact ~= cur.exact then
            return cand.exact > cur.exact
        end
        -- Tiled windows do not overlap except at borders: prefer a title bar hit.
        -- Floating/pinned windows stack by focus_history_id (lower is on top).
        if cand.layer == 1 then
            if cand.hit ~= cur.hit then
                return cand.hit > cur.hit
            end
            return cand.focus_id < cur.focus_id
        end
        if cand.focus_id ~= cur.focus_id then
            return cand.focus_id < cur.focus_id
        end
        return cand.hit > cur.hit
    end

    local border = 0
    if hl.get_config then
        local b = hl.get_config("general.border_size")
        if type(b) == "number" and b > 0 then
            border = b
        end
    end

    local best_win   = nil
    local best_score = nil

    for _, w in ipairs(hl.get_windows and hl.get_windows() or {}) do
        if visible_on_cursor_mon(w) then
            local at = read_vec2(w.at)
            local sz = read_vec2(w.size)
            if at and sz and sz.x > 0 and sz.y > 0 then
                local exact_x = (cx >= at.x) and (cx < at.x + sz.x)
                local pad_x   = exact_x or ((cx >= at.x - border) and (cx <= at.x + sz.x + border))
                if pad_x then
                    local exact_bar  = (bar_h > 0) and (cy >= at.y - bar_h) and (cy < at.y)
                    local exact_body = (cy >= at.y) and (cy < at.y + sz.y)
                    local pad_bar    = exact_bar or ((bar_h > 0) and (cy >= at.y - bar_h - border) and (cy < at.y))
                    local pad_body   = exact_body or ((cy >= at.y) and (cy <= at.y + sz.y + border))

                    if pad_bar or pad_body then
                        local on_special = (active_special_name ~= nil and w.workspace and w.workspace.name == active_special_name) and 1 or 0
                        local layer = w.pinned and 3 or (w.floating and 2 or 1)
                        local exact = (exact_x and (exact_bar or exact_body)) and 1 or 0
                        local hit   = pad_bar and 2 or 1
                        local fid   = type(w.focus_history_id) == "number" and w.focus_history_id or math.huge
                        local score = { special = on_special, layer = layer, exact = exact, hit = hit, focus_id = fid }
                        if is_better(score, best_score) then
                            best_win   = w
                            best_score = score
                        end
                    end
                end
            end
        end
    end

    return best_win
end

local function minimize_at_cursor(bar_height)
    local win = window_at_cursor(bar_height)
    if not win then
        return false
    end
    return minimize(win)
end

local function maximize_at_cursor(bar_height)
    local win = window_at_cursor(bar_height)
    if not win then
        return false
    end
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", window = win }))
    return true
end

local function close_at_cursor(bar_height)
    local win = window_at_cursor(bar_height)
    if not win then
        return false
    end
    hl.dispatch(hl.dsp.window.close({ window = win }))
    return true
end

--- Brings a window to the front from wherever it is: minimized, away for the desktop, or behind others
local function show(target)
    local win = resolve_window_and_key(target)
    if not win then
        return false
    end
    if on_minimized_ws(win) then
        return restore(win)
    end
    require("hyprland.floating").unpark(win)
    hl.dispatch(hl.dsp.focus({ window = win }))
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = win }))
    return true
end

--- A press on the program in the taskbar: the window in use goes, any other comes. Decided here and not in the
--- shell, which hears of a change later than the second of two quick presses
local function press(target)
    local win, key = resolve_window_and_key(target)
    local active = hl.get_active_window and hl.get_active_window() or nil
    if win and active and window_key(active) == key and not (win.workspace and win.workspace.special) then
        return minimize(win)
    end
    return show(win)
end

-- Recover persisted state (survives config reloads).
load_state()

-- Hook Hyprland events.
hl.on("window.minimize", function(win, on)
    if not win then
        return
    end
    if on == false then
        restore(win)
    elseif on then
        minimize(win)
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

hl.on("window.close", function(win)
    if not win then
        return
    end
    prune_window(win)
end)

hl.on("window.move_to_workspace", function(win, ws)
    if not win or in_transition then
        return
    end
    if ws and ws.name ~= SPECIAL_WS then
        prune_window(win)
    end
end)

return {
    SPECIAL_WS         = SPECIAL_WS,
    set_places         = set_places,
    minimize           = minimize,
    restore            = restore,
    restore_last       = restore_last,
    show               = show,
    press              = press,
    is_minimized       = is_minimized,
    window_at_cursor   = window_at_cursor,
    minimize_at_cursor = minimize_at_cursor,
    maximize_at_cursor = maximize_at_cursor,
    close_at_cursor    = close_at_cursor,
    get_state          = function() return state end,
    reload_state       = load_state,
}
