-- Small stand-in for Hyprland's Lua `hl` API used by tests/hypr/.

local M = {}

local function normalize_addr(addr)
    if type(addr) ~= "string" or addr == "" then
        return nil
    end
    local clean = addr:gsub("^address:", "")
    if not clean:match("^0[xX]") then
        clean = "0x" .. clean
    end
    return clean:lower()
end

local function deep_copy(val, seen)
    if type(val) ~= "table" then
        return val
    end
    seen = seen or {}
    if seen[val] then
        return seen[val]
    end
    local out = {}
    seen[val] = out
    for k, v in pairs(val) do
        out[deep_copy(k, seen)] = deep_copy(v, seen)
    end
    return out
end

local function is_composite_leaf(tbl)
    if tbl[1] ~= nil then
        return true
    end
    return tbl.colors ~= nil
        or tbl.top ~= nil or tbl.right ~= nil or tbl.bottom ~= nil or tbl.left ~= nil
        or (tbl.x ~= nil and tbl.y ~= nil)
end

function M.new()
    local env = {
        monitors           = {},
        workspaces         = {},
        windows            = {},
        active_monitor     = nil,
        active_window      = nil,
        cursor_pos         = nil,
        dispatches         = {},
        listeners          = {},
        binds              = {},
        submaps            = {},
        current_submap_def = nil,
        plugins            = {},
        loaded_plugins     = {},
        hyprbars_buttons   = {},
        config             = {},
        curves             = {},
        animations         = {},
        window_rules       = {},
        workspace_rules    = {},
        layer_rules        = {},
        env_vars           = {},
        notifications      = {},
        reject_window_move = false,
        timers             = {},
        events             = {},
    }

    local function find_monitor(sel)
        if type(sel) == "table" then
            return sel
        end
        for _, m in ipairs(env.monitors) do
            if m.name == sel or m.id == sel then
                return m
            end
        end
        return nil
    end

    local function find_workspace(sel)
        if type(sel) == "table" then
            return sel
        end
        local bare_name = type(sel) == "string" and sel:match("^name:(.+)$") or nil
        local num_sel = tonumber(sel)
        for _, ws in ipairs(env.workspaces) do
            if ws.addressable_name == sel
                or ws.id == sel
                or (num_sel and ws.id == num_sel)
                or ws.name == sel
                or (bare_name and ws.name == bare_name) then
                return ws
            end
        end
        return nil
    end

    local function get_or_create_workspace(sel)
        local ws = find_workspace(sel)
        if ws then
            return ws
        end

        local is_special = type(sel) == "string" and sel:match("^special:") ~= nil
        local bare_name = type(sel) == "string" and sel:match("^name:(.+)$") or nil
        local num_sel = tonumber(sel)
        local id = num_sel or (is_special and -99 or (bare_name and -1337 or nil))
        local name = bare_name or tostring(sel)
        local addressable_name = is_special and name or (bare_name and ("name:" .. bare_name) or tostring(sel))
        ws = {
            id               = id,
            name             = name,
            addressable_name = addressable_name,
            special          = is_special,
            monitor          = is_special and nil or (env.active_monitor or env.monitors[1]),
        }
        env.workspaces[#env.workspaces + 1] = ws
        return ws
    end

    local function find_window(sel)
        if sel == nil then
            return env.active_window
        end
        if type(sel) == "table" then
            return sel
        end
        local norm = normalize_addr(sel)
        for _, w in ipairs(env.windows) do
            if (norm and normalize_addr(w.address) == norm) or w.address == sel or w.stable_id == sel then
                return w
            end
        end
        return nil
    end

    local function emit(event, ...)
        local list = env.listeners[event]
        if not list then
            return
        end
        local copy = {}
        for i, item in ipairs(list) do
            copy[i] = item
        end
        for _, item in ipairs(copy) do
            if item.active then
                item.cb(...)
            end
        end
    end

    local function make_dsp(op)
        return function(args)
            return { op = op, args = args or {} }
        end
    end

    local function store_config(tbl, prefix)
        for k, v in pairs(tbl) do
            local key = prefix ~= "" and (prefix .. "." .. tostring(k)) or tostring(k)
            if type(v) ~= "table" or is_composite_leaf(v) or next(v) == nil then
                env.config[key] = deep_copy(v)
            else
                store_config(v, key)
            end
        end
    end

    local function make_rule_handle(list, spec)
        local handle = {
            spec    = deep_copy(spec),
            enabled = true,
        }
        function handle:set_enabled(on)
            self.enabled = on and true or false
        end
        function handle:is_enabled()
            return self.enabled
        end
        list[#list + 1] = handle
        return handle
    end

    local function monitor_at(x, y)
        for _, m in ipairs(env.monitors) do
            if m.enabled ~= false then
                local w = (type(m.width) == "number" and m.width > 0) and m.width or (m.mode and m.mode.width) or 0
                local h = (type(m.height) == "number" and m.height > 0) and m.height or (m.mode and m.mode.height) or 0
                local tr = m.transform or 0
                if math.floor(tr) % 2 == 1 then
                    w, h = h, w
                end
                local sc = (type(m.scale) == "number" and m.scale > 0) and m.scale or 1
                local lw = math.floor(w / sc)
                local lh = math.floor(h / sc)
                if x >= m.x and x < m.x + lw and y >= m.y and y < m.y + lh then
                    return m
                end
            end
        end
        return nil
    end

    local hl = {
        dsp = {
            focus    = make_dsp("focus"),
            no_op    = make_dsp("no_op"),
            global   = make_dsp("global"),
            exec_cmd = make_dsp("exec_cmd"),
            submap   = make_dsp("submap"),
            event    = make_dsp("event"),
            window   = {
                move       = make_dsp("window.move"),
                resize     = make_dsp("window.resize"),
                float      = make_dsp("window.float"),
                set_prop   = make_dsp("window.set_prop"),
                close      = make_dsp("window.close"),
                center     = make_dsp("window.center"),
                fullscreen = make_dsp("window.fullscreen"),
                pin        = make_dsp("window.pin"),
                drag       = make_dsp("window.drag"),
                cycle_next = make_dsp("window.cycle_next"),
                tag        = make_dsp("window.tag"),
                alter_zorder     = make_dsp("window.alter_zorder"),
                fullscreen_state = make_dsp("window.fullscreen_state"),
            },
            workspace = {
                move           = make_dsp("workspace.move"),
                toggle_special = make_dsp("workspace.toggle_special"),
            },
            group = {
                next   = make_dsp("group.next"),
                prev   = make_dsp("group.prev"),
                toggle = make_dsp("group.toggle"),
                lock   = make_dsp("group.lock"),
            },
        },
        plugin = {
            load = function(path)
                env.plugins[#env.plugins + 1] = path
            end,
            hyprbars = {
                add_button = function(spec)
                    env.hyprbars_buttons[#env.hyprbars_buttons + 1] = deep_copy(spec)
                end,
                set_icon = function() end,
                set_title = function() end,
                set_own_buttons = function() end, -- its absence means a build without our patches
            },
        },
        notification = {
            create = function(opts)
                env.notifications[#env.notifications + 1] = opts
            end,
        },
    }

    function hl.config(tbl)
        if type(tbl) ~= "table" then
            error("hl.config: argument must be a table")
        end
        store_config(tbl, "")
    end

    function hl.get_config(key)
        if env.config[key] ~= nil then
            return deep_copy(env.config[key]), nil
        end
        return nil, "no such config key: " .. tostring(key)
    end

    function hl.curve(name, spec)
        env.curves[name] = deep_copy(spec)
    end

    function hl.animation(spec)
        if type(spec) ~= "table" or not spec.leaf then
            error("hl.animation: expected a table with leaf")
        end
        env.animations[spec.leaf] = deep_copy(spec)
    end

    function hl.window_rule(spec)
        return make_rule_handle(env.window_rules, spec)
    end

    function hl.workspace_rule(spec)
        return make_rule_handle(env.workspace_rules, spec)
    end

    function hl.layer_rule(spec)
        return make_rule_handle(env.layer_rules, spec)
    end

    function hl.get_loaded_plugins()
        return env.loaded_plugins
    end

    function hl.on(event, cb)
        env.listeners[event] = env.listeners[event] or {}
        local entry = { cb = cb, active = true }
        env.listeners[event][#env.listeners[event] + 1] = entry
        return {
            remove    = function() entry.active = false end,
            is_active = function() return entry.active end,
        }
    end

    function hl.bind(keys, action, flags)
        local kb = {
            keys    = keys,
            action  = action,
            flags   = flags,
            submap  = env.current_submap_def or "",
            enabled = true,
            removed = false,
        }
        function kb:remove()
            self.removed = true
            self.enabled = false
        end
        function kb:unbind()
            self:remove()
        end
        function kb:set_enabled(on)
            self.enabled = on and true or false
        end
        function kb:is_enabled()
            return self.enabled and not self.removed
        end

        if env.current_submap_def then
            local sm = env.submaps[env.current_submap_def]
            sm.binds[#sm.binds + 1] = kb
        else
            env.binds[#env.binds + 1] = kb
        end
        return kb
    end

    function hl.env(key, val)
        env.env_vars[key] = val
    end

    function hl.define_submap(name, reset_or_fn, fn)
        local reset = nil
        local body = reset_or_fn
        if type(reset_or_fn) == "string" then
            reset = reset_or_fn
            body = fn
        end
        env.submaps[name] = { name = name, reset = reset, binds = {} }
        if type(body) == "function" then
            local prev = env.current_submap_def
            env.current_submap_def = name
            local ok, err = pcall(body)
            env.current_submap_def = prev
            if not ok then
                error(err, 0)
            end
        end
    end

    function hl.timer(cb, opts)
        local timer = { cb = cb, opts = opts, enabled = true }
        function timer:set_enabled(on) self.enabled = on and true or false end
        function timer:is_enabled() return self.enabled end
        env.timers[#env.timers + 1] = timer
        return timer
    end

    function hl.get_cursor_pos()
        return env.cursor_pos and { x = env.cursor_pos.x, y = env.cursor_pos.y } or nil
    end

    function hl.get_monitor_at(x, y)
        if type(x) == "table" then
            return monitor_at(x.x, x.y)
        end
        return monitor_at(x, y)
    end

    function hl.get_monitor_at_cursor()
        if not env.cursor_pos then
            return nil
        end
        return monitor_at(env.cursor_pos.x, env.cursor_pos.y)
    end

    function hl.get_monitors()
        return env.monitors
    end

    function hl.get_monitor(sel)
        return find_monitor(sel)
    end

    function hl.get_active_monitor()
        return env.active_monitor
    end

    function hl.get_workspaces()
        return env.workspaces
    end

    function hl.get_workspace(sel)
        return find_workspace(sel)
    end

    function hl.get_active_workspace(mon)
        local m = mon and find_monitor(mon) or env.active_monitor
        return m and m.active_workspace or nil
    end

    function hl.get_windows()
        return env.windows
    end

    function hl.get_window(sel)
        return find_window(sel)
    end

    function hl.get_active_window()
        return env.active_window
    end

    function hl.dispatch(action)
        if type(action) ~= "table" then
            return
        end
        env.dispatches[#env.dispatches + 1] = action

        local op   = action.op
        local args = action.args or {}

        if op == "window.move" then
            local win = find_window(args.window)
            if not win then
                return
            end
            if args.workspace ~= nil then
                if env.reject_window_move then
                    return
                end
                local ws = get_or_create_workspace(args.workspace)
                win.workspace = ws
                if ws.monitor then
                    win.monitor = ws.monitor
                end
                if args.follow ~= false and ws.monitor then
                    ws.monitor.active_workspace = ws
                    env.active_monitor = ws.monitor
                    env.active_window = win
                end
                emit("window.move_to_workspace", win, ws)
            elseif type(args.x) == "number" and type(args.y) == "number" then
                if args.relative then
                    win.at = { x = (win.at and win.at.x or 0) + args.x, y = (win.at and win.at.y or 0) + args.y }
                else
                    win.at = { x = args.x, y = args.y }
                end
            end
        elseif op == "window.resize" then
            local win = find_window(args.window)
            if not win then
                return
            end
            if type(args.x) == "number" and type(args.y) == "number" then
                if args.relative then
                    win.size = { x = (win.size and win.size.x or 0) + args.x, y = (win.size and win.size.y or 0) + args.y }
                else
                    win.size = { x = args.x, y = args.y }
                end
            end
        elseif op == "window.float" then
            local win = find_window(args.window)
            if not win then
                return
            end
            if args.action == "on" then
                win.floating = true
            elseif args.action == "off" then
                win.floating = false
            else
                win.floating = not win.floating
            end
        elseif op == "window.tag" then
            local win = find_window(args.window)
            local sign, name = args.tag:match("^([+-])(.+)$")
            local kept = {}
            for _, tag in ipairs(win.tags or {}) do
                if tag ~= name then
                    kept[#kept + 1] = tag
                end
            end
            if sign == "+" then
                kept[#kept + 1] = name
            end
            win.tags = kept
        elseif op == "event" then
            env.events[#env.events + 1] = args
        elseif op == "workspace.move" then
            local ws  = find_workspace(args.workspace)
            local mon = find_monitor(args.monitor)
            if ws and mon then
                ws.monitor = mon
                for _, w in ipairs(env.windows) do
                    if w.workspace == ws then
                        w.monitor = mon
                    end
                end
            end
        elseif op == "focus" then
            if args.window ~= nil then
                local win = find_window(args.window)
                if win then
                    env.active_window = win
                    if win.monitor then
                        env.active_monitor = win.monitor
                        if win.workspace and not win.workspace.special then
                            win.monitor.active_workspace = win.workspace
                        end
                    end
                end
            elseif args.workspace ~= nil then
                local ws = get_or_create_workspace(args.workspace)
                if ws.monitor then
                    ws.monitor.active_workspace = ws
                    env.active_monitor = ws.monitor
                end
            end
        end
    end

    -- Test helpers
    function env:add_monitor(spec)
        local mon = {
            id                       = spec.id or (#self.monitors + 1),
            name                     = spec.name or ("MON-" .. (#self.monitors + 1)),
            x                        = spec.x or 0,
            y                        = spec.y or 0,
            mode                     = spec.mode or { width = spec.width or 1920, height = spec.height or 1080 },
            width                    = spec.width or (spec.mode and spec.mode.width) or 1920,
            height                   = spec.height or (spec.mode and spec.mode.height) or 1080,
            scale                    = spec.scale ~= nil and spec.scale or 1,
            transform                = spec.transform or 0,
            reserved                 = spec.reserved or { 0, 0, 0, 0 },
            enabled                  = spec.enabled ~= false,
            active_workspace         = spec.active_workspace,
            active_special_workspace = spec.active_special_workspace,
        }
        self.monitors[#self.monitors + 1] = mon
        if not self.active_monitor then
            self.active_monitor = mon
        end
        return mon
    end

    function env:add_workspace(spec)
        local name = spec.name or tostring(spec.id)
        local is_special = spec.special or false
        local addressable = spec.addressable_name
        if not addressable then
            if is_special then
                addressable = name
            elseif type(spec.id) == "number" and spec.id > 0 then
                addressable = tostring(spec.id)
            else
                addressable = "name:" .. name
            end
        end
        local ws = {
            id               = spec.id,
            name             = name,
            addressable_name = addressable,
            special          = is_special,
            monitor          = spec.monitor or self.active_monitor,
        }
        self.workspaces[#self.workspaces + 1] = ws
        if ws.monitor and not ws.monitor.active_workspace and not ws.special then
            ws.monitor.active_workspace = ws
        end
        return ws
    end

    function env:add_window(spec)
        local ws  = spec.workspace or (self.active_monitor and self.active_monitor.active_workspace)
        local mon = spec.monitor or (ws and ws.monitor) or self.active_monitor
        local win = {
            address          = spec.address or string.format("0x%x", 0x1000 + #self.windows + 1),
            stable_id        = spec.stable_id or ("win-" .. (#self.windows + 1)),
            class            = spec.class or "app",
            title            = spec.title or "Window",
            mapped           = spec.mapped ~= false,
            hidden           = spec.hidden or false,
            visible          = spec.visible ~= false,
            floating         = spec.floating or false,
            pinned           = spec.pinned or false,
            focus_history_id = spec.focus_history_id ~= nil and spec.focus_history_id or #self.windows,
            at               = spec.at and { x = spec.at.x, y = spec.at.y } or { x = 0, y = 0 },
            size             = spec.size and { x = spec.size.x, y = spec.size.y } or { x = 800, y = 600 },
            workspace        = ws,
            monitor          = mon,
        }
        self.windows[#self.windows + 1] = win
        if not self.active_window then
            self.active_window = win
        end
        return win
    end

    function env:remove_workspace(ws)
        for i, item in ipairs(self.workspaces) do
            if item == ws then
                table.remove(self.workspaces, i)
                return
            end
        end
    end

    function env:remove_monitor(name)
        for i, m in ipairs(self.monitors) do
            if m.name == name then
                table.remove(self.monitors, i)
                if self.active_monitor == m then
                    self.active_monitor = self.monitors[1]
                end
                return
            end
        end
    end

    function env:close_window(win)
        for i, w in ipairs(self.windows) do
            if w == win then
                table.remove(self.windows, i)
                break
            end
        end
        if self.active_window == win then
            self.active_window = self.windows[1]
        end
        emit("window.close", win)
    end

    function env:emit(event, ...)
        emit(event, ...)
    end

    function env:run_timers()
        local due = self.timers
        self.timers = {}
        for _, timer in ipairs(due) do
            if timer.enabled then
                timer.cb()
            end
        end
    end

    function env:clear_dispatches()
        self.dispatches = {}
    end

    function env:clear_listeners()
        self.listeners = {}
    end

    env.hl = hl
    return env
end

return M
