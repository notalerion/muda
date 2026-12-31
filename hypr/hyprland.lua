local home       = os.getenv("HOME") or ""
-- Beside another desktop (`muda install --beside`) that folder is the other one's
local hypr       = _G.MUDA_HYPR_DIR or home .. "/.config/hypr"
local script_dir = debug.getinfo(1, "S").source:match("^@(.+)/[^/]+$") or hypr
package.path     = script_dir .. "/?.lua;" .. package.path .. ";" .. hypr .. "/?.lua;" .. home .. "/.config/caelestia/?.lua"

local function file_exists(path)
    local f = io.open(path, "r")
    if not f then return false end
    f:close()
    return true
end

-- Before anything that could fail: the shell again in safe mode, each press one step safer
local safe_release = os.getenv("MUDA_RELEASE") or ""
if safe_release ~= "" then
    hl.bind("SUPER + SHIFT + Escape", hl.dsp.exec_cmd("'" .. safe_release:gsub("'", "'\\''") .. "/bin/muda' shell safe"))
end

-- Create a file if it doesn't exist, optionally with initial content
local function maybe_create(file, content)
    local f = io.open(file)

    if f then
        f:close()
        return true
    end

    f = io.open(file, "w")
    if not f then return false end

    if content then f:write(content) end
    f:close()
    return true
end

-- Copy src to dst, but only if dst doesn't already exist
local function maybe_copy(src, dst)
    local out = io.open(dst)
    if out then
        out:close()
        return
    end

    local input = io.open(src, "r")
    if not input then return end

    out = io.open(dst, "w")
    if out then
        out:write(input:read("*a"))
        out:close()
    end
    input:close()
end

-- Maybe set current colours to defaults (fall back to scheme.default when read-only/sandboxed)
maybe_copy(script_dir .. "/scheme/default.lua", hypr .. "/scheme/current.lua")
if not file_exists(script_dir .. "/scheme/current.lua") and not file_exists(hypr .. "/scheme/current.lua") then
    package.preload["scheme.current"] = function()
        return require("scheme.default")
    end
end

local function notify(text, icon)
    if hl.notification and hl.notification.create then
        hl.notification.create({
            text    = text,
            timeout = 5000,
            icon    = icon or "warning",
        })
    end
end

-- User variables
local overrides = {}
if maybe_create(home .. "/.config/caelestia/hypr-vars.lua", "return {}\n") then
    local ok, loaded = pcall(require, "hypr-vars")
    if ok then
        overrides = loaded
    else
        notify("Failed to load hypr-vars.lua: " .. tostring(loaded), "error")
    end
end

if type(overrides) == "table" then
    local vars = require("variables")
    for k, v in pairs(overrides) do
        vars[k] = v
    end

    local deprecated = {
        "terminal",
        "browser",
        "editor",
        "fileExplorer",
        "audioSettings",
    }
    for _, k in ipairs(deprecated) do
        if overrides[k] ~= nil then
            notify(k .. " is a deprecated option. Use config.json instead.", "warning")
        end
    end
elseif overrides ~= nil then
    notify("hypr-vars.lua does not return a table. Variable overrides will be ignored.", "error")
end

-- Optional untracked machine.local.lua:
-- Look in ~/.config/hypr first so release updates keep per-machine monitors,
-- then fall back to next to this script.
-- Format: return { monitors = { { output = "DP-1", mode = "preferred", position = "auto", scale = 1 } } }
local outputs_of_user = {}
local function load_machine_monitors()
    local path = hypr .. "/machine.local.lua"
    if not file_exists(path) then
        path = script_dir .. "/machine.local.lua"
        if not file_exists(path) then
            return false
        end
    end

    local has_fallback = false
    local ok, data = pcall(dofile, path)
    if ok and type(data) == "table" then
        local monitors = type(data.monitors) == "table" and data.monitors or data
        for _, mon in ipairs(monitors) do
            if type(mon) == "table" then
                if mon.output == "" then
                    has_fallback = true
                end
                outputs_of_user[#outputs_of_user + 1] = mon.output
                hl.monitor(mon)
            end
        end
    else
        notify("Failed to load machine.local.lua: " .. tostring(ok and "expected a table" or data), "error")
    end

    return has_fallback
end

local function is_plugin_loaded(name)
    if not hl.get_loaded_plugins then
        return false
    end
    for _, p in ipairs(hl.get_loaded_plugins() or {}) do
        if p and p.name == name then
            return true
        end
    end
    return false
end

local function read_plugin_stamp(base)
    local f = io.open(base .. ".built-for", "r")
    if not f then
        return nil
    end
    local commit, size = f:read("l"), f:read("n")
    f:close()
    return commit, size
end

local function load_stamped_plugin(base, label, rebuild_hint)
    local so = io.open(base .. ".so", "rb")
    if not so then
        return false
    end
    local size = so:seek("end")
    so:close()

    -- A plugin built for another Hyprland commit, or a cut-off file, can crash
    -- startup; check the build stamp before calling hl.plugin.load.
    local running = (os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or ""):match("^(%x+)_")
    local commit, full_size = read_plugin_stamp(base)
    if not running or running ~= commit or size ~= full_size then
        notify(label .. " is off, run " .. rebuild_hint .. ": it is damaged or was built for another Hyprland", "warning")
        return false
    end

    local ok, err = pcall(hl.plugin.load, base .. ".so")
    if not ok then
        notify("Failed to load " .. label .. ", run " .. rebuild_hint .. ": " .. tostring(err), "warning")
        return false
    end
    return true
end

local function load_optional_plugins()
    -- The LTS start file sets _G.MUDA_PLUGINS = false when Hyprland's ABI
    -- changed since the plugins were built; skip silently in that case.
    if _G.MUDA_PLUGINS == false then
        return
    end
    if not (hl.plugin and hl.plugin.load) then
        return
    end

    -- Hyprland's hl.plugin.load is declarative: every config pass must call it
    -- for every desired plugin, or Hyprland unloads the plugin and reloads in a loop.
    local repo_root = script_dir .. "/.."

    -- minimize-request: check release build/plugins first, then local build
    local min_bases = {
        repo_root .. "/build/plugins/minimize-request",
        repo_root .. "/plugins/minimize-request/minimize-request",
    }
    for _, base in ipairs(min_bases) do
        if file_exists(base .. ".so") then
            load_stamped_plugin(base, "minimize-request", "make -C plugins/minimize-request")
            break
        end
    end

    -- dynamic-cursors: load only through plugins/dynamic-cursors/load.lua so
    -- its commit/size stamp guard is never bypassed.
    local dc_loader = repo_root .. "/plugins/dynamic-cursors/load.lua"
    if file_exists(dc_loader) then
        local ok, err = pcall(dofile, dc_loader)
        if not ok then
            notify("Failed to load dynamic-cursors plugin: " .. tostring(err), "warning")
        end
    end

    -- hyprbars: optional title bars for SSD windows (enabled only by windows profile).
    load_stamped_plugin(repo_root .. "/build/plugins/hyprbars", "hyprbars", "plugins/hyprbars/build.sh")
    if is_plugin_loaded("hyprbars") then
        pcall(hl.config, { plugin = { hyprbars = { enabled = false } } })
    end
end

-- Monitor conf from machine file, with auto-scaled fallback for unknown outputs
if not load_machine_monitors() then
    hl.monitor({
        output   = "",
        mode     = "preferred",
        position = "auto",
        scale    = "auto",
    })
end

-- What the user kept in Settings > Display (shell/profiles/services/displays.qml)
local function load_kept_displays()
    local state = os.getenv("XDG_STATE_HOME") or (home .. "/.local/state")
    local f = io.open(state .. "/caelestia/displays.json", "r")
    if not f then
        return
    end
    local text = f:read("a")
    f:close()
    local ok, json = pcall(dofile, script_dir .. "/utils/json.lua")
    local read, data = pcall(ok and json.decode or error, text)
    if not read or type(data) ~= "table" or type(data.screens) ~= "table" then
        return
    end
    local with_sum = {}
    for key in pairs(data.screens) do
        local text = key:match("^(desc:.*)#%x+$")
        if text then with_sum[text] = (with_sum[text] or 0) + 1 end
    end
    for key, s in pairs(data.screens) do
        local text   = key:match("^(desc:.*)#%x+$")
        local output = text or key
        local alone  = text and with_sum[text] == 1 or not text and with_sum[key] ~= 1 and not key:match("^desc:.*@[%w-]+$")
        if alone and type(s) == "table" and tonumber(s.width) and tonumber(s.height) and tonumber(s.rate) and tonumber(s.x) and tonumber(s.y) then
            pcall(hl.monitor, {
                output    = output,
                mode      = string.format("%dx%d@%.3f", s.width, s.height, s.rate),
                position  = string.format("%dx%d", s.x, s.y),
                scale     = tonumber(s.scale) or 1,
                transform = tonumber(s.transform) or 0,
            })
        end
    end
end
load_kept_displays()

-- Load optional compositor plugins when built and enabled
load_optional_plugins()

-- Configs
require("hyprland.env")
require("hyprland.general")
require("hyprland.input")
require("hyprland.misc")
local animations = require("hyprland.animations")
require("hyprland.decoration")
require("hyprland.group")
require("hyprland.execs")
require("hyprland.rules")
require("hyprland.gestures")
require("hyprland.minimize")
require("hyprland.handover")
require("hyprland.keybinds")
local shown, trouble = pcall(function() require("hyprland.displays").start() end)
if not shown then notify("Main display is off: " .. tostring(trouble), "warning") end

-- User configs (record user animation/curve overrides before profiles load)
if maybe_create(home .. "/.config/caelestia/hypr-user.lua") then
    local real_hl = hl
    local proxy_hl = animations.wrap_hl(real_hl)
    rawset(proxy_hl, "monitor", function(spec)
        outputs_of_user[#outputs_of_user + 1] = spec.output
        return real_hl.monitor(spec)
    end)
    local wrapped = pcall(function() _G.hl = proxy_hl end)
    local ok, err = pcall(require, "hypr-user")
    if wrapped then
        _G.hl = real_hl
    end
    if not ok then
        notify("Failed to load hypr-user.lua: " .. tostring(err), "error")
    end
end
local fitted, why = pcall(function() require("hyprland.displays").set_up_all(outputs_of_user) end)
if not fitted then notify("New displays keep their usual resolution: " .. tostring(why), "warning") end

-- Profiles (loaded after user configs so saved profiles stay active on reload
-- and undo restores user overrides instead of overwriting them)
require("hyprland.profiles")
