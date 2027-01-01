local function logical_size(screen)
    if not screen then
        return nil
    end

    -- In Hyprland 0.57.2 Lua, screen.{width,height} are raw physical pixels
    -- while screen.mode.{width,height} is already rotated by screen.transform.
    -- Prefer raw width/height so odd transforms never double-swap.
    local w, h
    if type(screen.width) == "number" and type(screen.height) == "number"
        and screen.width > 0 and screen.height > 0 then
        w, h = screen.width, screen.height
    else
        local mode = screen.mode
        w = mode and mode.width
        h = mode and mode.height
    end
    if type(w) ~= "number" or type(h) ~= "number" or w <= 0 or h <= 0 then
        return nil
    end

    local scale = screen.scale
    if type(scale) ~= "number" or scale <= 0 then
        scale = 1
    end

    local transform = screen.transform
    if type(transform) == "number" and (math.floor(transform) % 2 == 1) then
        w, h = h, w
    end

    return {
        width  = math.floor(w / scale),
        height = math.floor(h / scale),
    }
end

local function resize_by_screen(x, y, screen)
    screen = screen or hl.get_active_monitor()
    local size = logical_size(screen)

    if size then
        if not (x == 0 and y == 0) then
            local w = (x and x > 0) and math.floor(size.width * x / 100) or size.width
            local h = (y and y > 0) and math.floor(size.height * y / 100) or size.height
            return { x = w, y = h, relative = false }
        end
    end
end

local function resize_active_window(x, y)
    return function() -- returning the function so hl reloads everytime correctly
        local win = hl.get_active_window()
        if win and win.size then
            local w = (win.size.x * (x / 100)) or 800
            local h = (win.size.y * (y / 100)) or 600

            hl.dispatch(hl.dsp.window.resize({ x = w, y = h, relative = true }))
        else
            hl.dispatch(hl.dsp.no_op())
        end
    end
end

local function resizer(window, x_percent, y_percent, actions)
    for _, action in ipairs(actions) do
        hl.dispatch(action)
    end
    local size = resize_by_screen(x_percent, y_percent, window.monitor)
    if size then
        size.window = window
        hl.dispatch(hl.dsp.window.resize(size))
    end
end

local function move_actions(win)
    local screen = win and win.monitor or hl.get_active_monitor()
    local size = logical_size(screen)

    if size and win and win.size and type(win.size.x) == "number" and type(win.size.y) == "number" and win.size.y > 0 then
        local monitor_height = size.height
        local monitor_width  = size.width

        local scale_factor   = (monitor_height / 4) / win.size.y

        local target_width   = win.size.x * scale_factor
        local target_height  = win.size.y * scale_factor

        local x_resize       = math.floor(math.max(200, target_width))
        local y_resize       = math.floor(math.max(150, target_height))

        local offset         = math.min(monitor_width, monitor_height) * 0.03

        local screen_x       = screen.x or (screen.position and screen.position.x) or 0
        local screen_y       = screen.y or (screen.position and screen.position.y) or 0
        local move_x         = math.floor(screen_x + monitor_width - x_resize - offset)
        local move_y         = math.floor(screen_y + monitor_height - y_resize - offset)

        return {
            hl.dsp.window.resize({ x = x_resize, y = y_resize, window = win }),
            hl.dsp.window.move({ x = move_x, y = move_y, relative = false, window = win }),
            hl.dsp.window.set_prop({ prop = "keep_aspect_ratio", value = "true", window = win })
        }
    end
end

-- Toggle function
local files      = require("utils.files")
local json       = require("utils.json") -- rxi's peak library
local vars       = require("variables")

-- Default config
local function default_config()
    return {
        communication = {
            discord  = { enable = true, match = { { class = "discord" } }, command = { "discord" }, move = true },
            whatsapp = { enable = true, match = { { class = "whatsapp" } }, move = true },
        },
        music = {
            spotify = {
                enable  = true,
                match   = { { class = "Spotify" }, { initial_title = "Spotify" }, { initial_title = "Spotify Free" } },
                command = { "spicetify", "watch", "-s" },
                move    = true,
            },
            feishin = { enable = true, match = { { class = "feishin" } }, move = true },
        },
        sysmon = {
            btop = {
                enable  = true,
                match   = { { class = "btop", title = "btop", workspace = { name = "special:sysmon" } } },
                command = { "foot", "-a", "btop", "-T", "btop", "fish", "-C", "exec btop" },
            },
        },
        todo = {
            todoist = { enable = true, match = { { class = "todoist" } }, command = { "todoist" }, move = true },
        },
    }
end

local function merge(default_conf, user_conf)
    for category, apps in pairs(user_conf) do
        default_conf[category] = default_conf[category] or {}

        for app_name, options in pairs(apps) do
            default_conf[category][app_name] = default_conf[category][app_name] or {}

            for key, value in pairs(options) do
                default_conf[category][app_name][key] = value
            end
        end
    end
end

-- Get a field from an object. Allows mapping camelCase to snake_case fields.
local function get_field(obj, key)
    local value = obj[key]
    if value == nil and type(key) == "string" then
        value = obj[(key:gsub("(%u)", "_%1")):lower()] -- Try convert camelCase to snake_case
    end
    return value
end

local function deep_match(actual, expected)
    if type(expected) == "table" then
        if type(actual) ~= "table" and type(actual) ~= "userdata" then
            return false
        end

        for key, sub_expected in pairs(expected) do
            if not deep_match(get_field(actual, key), sub_expected) then
                return false
            end
        end
        return true
    else
        return actual and string.find(tostring(actual), tostring(expected), 1, true)
    end
end

local function windows_of(app)
    local out = {}
    for _, window in ipairs(hl.get_windows() or {}) do
        for _, rule in ipairs(app.match or {}) do
            if deep_match(window, rule) then
                out[#out + 1] = window
                break
            end
        end
    end
    return out
end

local function shell_join(argv)
    local quoted = {}
    for i, arg in ipairs(argv) do
        quoted[i] = files.quoted(tostring(arg))
    end
    return table.concat(quoted, " ")
end

-- Merge user config with defaults
local function load_toggle_config()
    local config = default_config()

    local content = files.text(files.config("caelestia/cli.json")) -- CLI config
    if not content then
        return config
    end

    local recognized, conf_or_error = pcall(json.decode, content)
    if recognized and type(conf_or_error) == "table" then
        merge(config, conf_or_error.toggles or {})
    else
        -- Invalid cli.json: notify and fall back to defaults.
        -- conf_or_error holds the parse error (string) or a non-table value on success.
        local reason = recognized and "Expected a JSON object" or tostring(conf_or_error):gsub("^.-:%d+: ", "")
        hl.exec_cmd("notify-send -a Muda -i dialog-error " .. shell_join({ "cli.json cannot be read", reason }))
    end

    return config
end

-- Ensure every configured app is present on the special workspace: spawn it if
-- it isn't running, otherwise move any stray clients onto the workspace.
local function place_apps(apps, special_workspace)
    local target = "special:" .. special_workspace

    for _, app in pairs(apps) do
        local running = app.enable and windows_of(app) or {}
        if app.enable and #running == 0 and app.command then
            hl.dispatch(hl.dsp.exec_cmd(shell_join(app.command), { workspace = target }))
        end
        for _, window in ipairs(app.move and running or {}) do
            if not (window.workspace and window.workspace.name == target) then
                hl.dispatch(hl.dsp.window.move({ window = window, workspace = target, follow = false }))
            end
        end
    end
end

local function toggle(special_workspace)
    return function()
        local active_workspace = hl.get_active_special_workspace()

        -- Generic special workspace toggle: close if any is open (if configured), or toggle "special"
        if special_workspace == "specialws" then
            local close_any = vars.specialWsCloseAny == nil or vars.specialWsCloseAny
            local target = close_any and active_workspace and active_workspace.name:gsub("^special:", "") or "special"
            return hl.dispatch(hl.dsp.workspace.toggle_special(target))
        end

        local on_correct_ws = active_workspace and active_workspace.name == "special:" .. special_workspace

        -- Focus workspace before apps
        if not on_correct_ws then
            hl.dispatch(hl.dsp.focus({ workspace = "special:" .. special_workspace }))
        end

        local apps = load_toggle_config()[special_workspace]
        if apps then
            place_apps(apps, special_workspace)
        end

        -- Hide workspace if already active
        if on_correct_ws then
            hl.dispatch(hl.dsp.workspace.toggle_special(special_workspace))
        end
    end
end

return {
    logical_size         = logical_size,
    resizer              = resizer,
    resize_by_screen     = resize_by_screen,
    resize_active_window = resize_active_window,
    move_actions         = move_actions,
    toggle               = toggle,
}
