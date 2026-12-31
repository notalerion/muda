-- Tests for H1:
-- - hypr/hyprland/profiles.lua + hypr/profiles/windows.lua (live apply, undo, reload, rollback, hyprbars)
-- - sharedinput submap in hypr/hyprland/keybinds.lua
-- - cursor-targeted title bar actions in hypr/hyprland/minimize.lua

local mock_hl = require("mock_hl")

local function with_fresh_profiles(fn)
    local tmp_state = os.tmpname()
    os.remove(tmp_state)
    _G.MUDA_HYPR_PROFILE_STATE = tmp_state
    _G.MUDA_HYPR_PROFILES_DIR  = nil

    local env = mock_hl.new()
    _G.hl = env.hl

    -- Load base Hyprland configs so hl.get_config sees real base defaults.
    package.loaded["hyprland.general"]    = nil
    package.loaded["hyprland.decoration"] = nil
    package.loaded["hyprland.animations"] = nil
    package.loaded["hyprland.snap"]       = nil
    package.loaded["hyprland.floating"]   = nil
    package.loaded["hyprland.displays"]   = nil
    package.loaded["hyprland.titlebars"]  = nil
    package.loaded["hyprland.frame"]      = nil
    package.loaded["hyprland.profiles"]   = nil
    _G._muda_keybinds = nil

    require("hyprland.general")
    require("hyprland.decoration")
    require("hyprland.animations")
    env.hl.config({
        general = {
            resize_on_border        = false,
            extend_border_grab_area = 15,
            hover_icon_on_border    = true,
            snap                    = {
                enabled      = false,
                window_gap   = 10,
                monitor_gap  = 10,
                respect_gaps = false,
            },
        },
        decoration = {
            active_opacity   = 1.0,
            inactive_opacity = 1.0,
            blur             = {
                noise             = 0.0117,
                vibrancy          = 0.1696,
                vibrancy_darkness = 0.0,
                contrast          = 0.8916,
                brightness        = 0.8172,
            },
        },
    })

    local ok, err = pcall(fn, env, tmp_state)

    os.remove(tmp_state)
    os.remove(tmp_state .. ".tmp")
    _G.MUDA_HYPR_PROFILE_STATE = nil
    _G.MUDA_HYPR_PROFILES_DIR  = nil

    if not ok then
        error(err, 0)
    end
end

local function load_profiles()
    package.loaded["hyprland.profiles"] = nil
    return require("hyprland.profiles")
end

local function with_fresh_minimize(fn)
    local tmp = os.tmpname()
    os.remove(tmp)
    _G.MUDA_MINIMIZE_STATE = tmp

    local env = mock_hl.new()
    _G.hl = env.hl

    package.loaded["utils.functions"]   = nil
    package.loaded["hyprland.minimize"] = nil

    local ok, err = pcall(fn, env)

    os.remove(tmp)
    os.remove(tmp .. ".tmp")
    _G.MUDA_MINIMIZE_STATE = nil

    if not ok then
        error(err, 0)
    end
end

local function find_rule(list, name)
    for _, handle in ipairs(list) do
        if handle.spec and handle.spec.name == name then
            return handle
        end
    end
    return nil
end

local function all_rules_state(list, expected)
    for _, handle in ipairs(list) do
        if handle:is_enabled() ~= expected then
            return false
        end
    end
    return true
end

local function run(t)
    t.case("profiles: nothing.lua follows light and dark, works without title bars and is undone cleanly", function()
        with_fresh_profiles(function(env)
            local base_active   = env.hl.get_config("general.col.active_border")
            local base_rounding = env.hl.get_config("decoration.rounding")
            local profiles = load_profiles()

            local ok, err = profiles.apply("nothing", nil, { mode = "dark" })
            t.eq(ok, true, tostring(err))
            t.eq(env.hl.get_config("general.col.active_border"), "rgb(5a5a5a)")
            t.eq(env.hl.get_config("general.col.inactive_border"), "rgb(2a2a2a)")
            t.eq(env.hl.get_config("decoration.rounding"), 14)

            t.eq(profiles.apply("nothing", nil, { mode = "light" }), true)
            t.eq(env.hl.get_config("general.col.active_border"), "rgb(8c8c8c)")

            t.eq(profiles.reset(), true)
            t.eq(env.hl.get_config("general.col.active_border"), base_active)
            t.eq(env.hl.get_config("decoration.rounding"), base_rounding)
            t.eq(all_rules_state(env.window_rules, false), true)
        end)
    end)

    t.case("profiles: windows.lua applies live and reset undoes every change cleanly", function()
        with_fresh_profiles(function(env)
            local base_gaps_in     = env.hl.get_config("general.gaps_in")
            local base_gaps_out    = env.hl.get_config("general.gaps_out")
            local base_gaps_ws     = env.hl.get_config("general.gaps_workspaces")
            local base_border      = env.hl.get_config("general.border_size")
            local base_active_col  = env.hl.get_config("general.col.active_border")
            local base_rounding    = env.hl.get_config("decoration.rounding")
            local base_blur_size   = env.hl.get_config("decoration.blur.size")
            local base_blur_passes = env.hl.get_config("decoration.blur.passes")
            local base_blur_noise  = env.hl.get_config("decoration.blur.noise")
            local base_blur_vib    = env.hl.get_config("decoration.blur.vibrancy")
            local base_shadow_rng  = env.hl.get_config("decoration.shadow.range")

            local profiles = load_profiles()
            t.eq(profiles.current(), "default")

            local ok, err = profiles.apply("windows")
            t.eq(ok, true, tostring(err))
            t.eq(profiles.current(), "windows")

            -- Verify windows overrides took effect
            t.eq(env.hl.get_config("general.gaps_in"), 2)
            t.eq(env.hl.get_config("general.gaps_out"), 4)
            t.eq(env.hl.get_config("general.gaps_workspaces"), 0)
            t.eq(env.hl.get_config("general.resize_on_border"), true)
            t.eq(env.hl.get_config("general.extend_border_grab_area"), 8)
            t.eq(env.hl.get_config("general.snap.enabled"), false)
            t.eq(env.hl.get_config("general.col.active_border"), "rgba(75757566)")
            t.eq(env.hl.get_config("decoration.rounding"), 8)
            t.eq(env.hl.get_config("decoration.blur.size"), 10)
            t.eq(env.hl.get_config("decoration.blur.passes"), 3)
            t.eq(env.hl.get_config("decoration.blur.vibrancy"), 0.25)
            t.eq(env.hl.get_config("decoration.blur.noise"), 0.02)
            t.eq(env.hl.get_config("decoration.blur.contrast"), 1.0)
            t.eq(env.hl.get_config("decoration.blur.brightness"), 1.0)
            t.eq(env.hl.get_config("decoration.shadow.range"), 16)
            t.eq(env.animations.windowsIn.speed, 2.5)
            t.eq(env.animations.windowsIn.bezier, "winFluentDecel")
            t.eq(#env.window_rules, 5)
            t.eq(all_rules_state(env.window_rules, true), true)
            t.eq(#env.workspace_rules, 2)
            t.eq(all_rules_state(env.workspace_rules, true), true)
            t.eq(#env.layer_rules, 5) -- no movement, two for the bar, acrylic, mica
            t.eq(env.layer_rules[1]:is_enabled(), true)
            local bar
            for _, rule in ipairs(env.layer_rules) do
                bar = rule.spec.name == "muda-profile-windows-bar-blur" and rule or bar
            end
            t.eq(bar.spec.blur, true)
            t.eq(bar.spec.blur_popups, true)
            t.eq(bar.spec.ignore_alpha, 0.5)

            -- Reset must undo every config key, animation, and rule back to base
            local rok, rerr = profiles.reset()
            t.eq(rok, true, tostring(rerr))
            t.eq(profiles.current(), "default")

            t.eq(env.hl.get_config("general.gaps_in"), base_gaps_in)
            t.eq(env.hl.get_config("general.gaps_out"), base_gaps_out)
            t.eq(env.hl.get_config("general.gaps_workspaces"), base_gaps_ws)
            t.eq(env.hl.get_config("general.resize_on_border"), false)
            t.eq(env.hl.get_config("general.snap.enabled"), true)
            t.eq(env.hl.get_config("general.border_size"), base_border)
            t.eq(env.hl.get_config("general.col.active_border"), base_active_col)
            t.eq(env.hl.get_config("decoration.rounding"), base_rounding)
            t.eq(env.hl.get_config("decoration.blur.size"), base_blur_size)
            t.eq(env.hl.get_config("decoration.blur.passes"), base_blur_passes)
            t.eq(env.hl.get_config("decoration.blur.noise"), base_blur_noise)
            t.eq(env.hl.get_config("decoration.blur.vibrancy"), base_blur_vib)
            t.eq(env.hl.get_config("decoration.shadow.range"), base_shadow_rng)
            t.eq(env.animations.windowsIn.speed, 5)
            t.eq(env.animations.windowsIn.bezier, "emphasizedDecel")
            t.eq(env.animations.specialWorkspace.style, "slidefadevert 15%")
            t.eq(all_rules_state(env.window_rules, false), true)
            t.eq(all_rules_state(env.workspace_rules, false), true)
            t.eq(all_rules_state(env.layer_rules, false), true)
        end)
    end)

    t.case("profiles: 50 live switches reuse rule handles without leaking", function()
        with_fresh_profiles(function(env)
            local profiles = load_profiles()
            local handles
            for _ = 1, 50 do
                t.eq(profiles.apply("windows"), true)
                t.eq(all_rules_state(env.window_rules, true), true)
                t.eq(env.layer_rules[1]:is_enabled(), true)
                t.eq(profiles.reset(), true)
                t.eq(all_rules_state(env.window_rules, false), true)
                t.eq(env.layer_rules[1]:is_enabled(), false)
                handles = handles or #env.layer_rules
            end
            t.eq(#env.window_rules, 5)
            t.eq(#env.workspace_rules, 2)
            t.eq(#env.layer_rules, handles)
        end)
    end)

    t.case("profiles: fallback inheritance and config reload persistence", function()
        with_fresh_profiles(function(env)
            local profiles1 = load_profiles()
            t.eq(profiles1.apply("windows-custom", "windows"), true)
            t.eq(profiles1.current(), "windows-custom")
            t.eq(env.hl.get_config("general.gaps_in"), 2)

            -- Simulate Hyprland config reload: fresh base config, reload profiles.lua
            local env2 = mock_hl.new()
            _G.hl = env2.hl
            package.loaded["hyprland.general"]    = nil
            package.loaded["hyprland.decoration"] = nil
            package.loaded["hyprland.animations"] = nil
            require("hyprland.general")
            require("hyprland.decoration")
            require("hyprland.animations")

            local profiles2 = load_profiles()
            t.eq(profiles2.current(), "windows-custom")
            t.eq(env2.hl.get_config("general.gaps_in"), 2)
            t.eq(env2.hl.get_config("decoration.rounding"), 8)
        end)
    end)

    t.case("profiles: user config and animation overrides survive apply, reload, and reset", function()
        with_fresh_profiles(function(env)
            local animations = require("hyprland.animations")

            -- Simulate hypr-user.lua setting custom gaps and animation speed through wrap_hl
            local function run_user_overrides(target_env, anim_mod)
                local real_hl = _G.hl
                _G.hl = anim_mod.wrap_hl(real_hl)
                _G.hl.config({ general = { gaps_in = 77 } })
                _G.hl.animation({ leaf = "windowsIn", enabled = true, speed = 9, bezier = "emphasizedDecel" })
                _G.hl = real_hl
                t.eq(target_env.hl.get_config("general.gaps_in"), 77)
                t.eq(target_env.animations.windowsIn.speed, 9)
            end

            run_user_overrides(env, animations)

            -- Without reload: apply("windows") then reset() must restore user's 77 and speed 9
            local profiles1 = load_profiles()
            t.eq(profiles1.apply("windows"), true)
            t.eq(env.hl.get_config("general.gaps_in"), 2)
            t.eq(env.animations.windowsIn.speed, 2.5)

            t.eq(profiles1.reset(), true)
            t.eq(env.hl.get_config("general.gaps_in"), 77)
            t.eq(env.animations.windowsIn.speed, 9)

            -- Re-apply windows, then simulate full config reload (base -> user overrides -> profiles)
            t.eq(profiles1.apply("windows"), true)
            t.eq(env.hl.get_config("general.gaps_in"), 2)

            local env2 = mock_hl.new()
            _G.hl = env2.hl
            package.loaded["hyprland.general"]    = nil
            package.loaded["hyprland.decoration"] = nil
            package.loaded["hyprland.animations"] = nil
            require("hyprland.general")
            require("hyprland.decoration")
            local anim2 = require("hyprland.animations")
            run_user_overrides(env2, anim2)

            -- Profiles loads AFTER hypr-user.lua: must re-apply windows (2, speed 2.5)
            -- and remember user's 77 and speed 9 so reset() restores them.
            local profiles2 = load_profiles()
            t.eq(profiles2.current(), "windows")
            t.eq(env2.hl.get_config("general.gaps_in"), 2)
            t.eq(env2.animations.windowsIn.speed, 2.5)

            t.eq(profiles2.reset(), true)
            t.eq(profiles2.current(), "default")
            t.eq(env2.hl.get_config("general.gaps_in"), 77)
            t.eq(env2.animations.windowsIn.speed, 9)
        end)
    end)

    t.case("profiles: broken profile rolls back cleanly and invalid names are rejected", function()
        with_fresh_profiles(function(env)
            local tmp_dir = os.tmpname()
            os.remove(tmp_dir)
            -- Write a temporary broken profile alongside a copy of windows.lua using /tmp prefix
            local broken_path = tmp_dir .. "_broken.lua"
            local ok_dir, dir_err = pcall(function()
                local f = assert(io.open(broken_path, "w"))
                f:write([[
return {
    config = { general = { gaps_in = 99 } },
    window_rules = { { name = "broken-rule", match = { class = "foo" }, float = true } },
    apply = function()
        error("simulated profile failure")
    end,
}
]])
                f:close()
            end)
            t.ok(ok_dir, tostring(dir_err))

            local profiles = load_profiles()
            t.eq(profiles.apply("windows"), true)
            t.eq(env.hl.get_config("general.gaps_in"), 2)

            -- Invalid names rejected before touching active profile
            local bad1 = profiles.apply("../etc/passwd")
            t.eq(bad1, false)
            local bad2 = profiles.apply("")
            t.eq(bad2, false)
            t.eq(profiles.current(), "windows")

            -- Point profiles dir to the temp file's directory and apply the broken profile by basename
            local broken_dir, broken_name = broken_path:match("^(.+)/([^/]+)%.lua$")
            t.ok(broken_dir ~= nil and broken_name ~= nil, "parsed temp broken profile path")
            _G.MUDA_HYPR_PROFILES_DIR = broken_dir
            local bok, berr = profiles.apply(broken_name)
            os.remove(broken_path)

            t.eq(bok, false)
            t.ok(tostring(berr):find("simulated profile failure", 1, true) ~= nil, "error message propagated")
            -- Previous profile ("windows") must be restored and broken rule disabled
            t.eq(profiles.current(), "windows")
            t.eq(env.hl.get_config("general.gaps_in"), 2)
            t.eq(find_rule(env.window_rules, "muda-profile-windows-opaque"):is_enabled(), true)
            t.eq(find_rule(env.window_rules, "muda-profile-windows-float"):is_enabled(), true)
            t.eq(find_rule(env.window_rules, "broken-rule"):is_enabled(), false)
        end)
    end)

    t.case("profiles: windows.lua configures hyprbars only when plugin is loaded and undoes it", function()
        with_fresh_profiles(function(env)
            local profiles = load_profiles()

            -- Without hyprbars loaded: no plugin config, no buttons, no hyprbars:no_bar rule
            t.eq(profiles.apply("windows"), true)
            t.eq(env.hl.get_config("plugin.hyprbars.enabled"), nil)
            t.eq(env.hl.get_config("plugin.hyprbars.bar_height"), nil)
            t.eq(#env.hyprbars_buttons, 0)
            t.eq(find_rule(env.window_rules, "muda-profile-windows-own-frame-1"), nil)
            t.eq(profiles.reset(), true)

            -- With hyprbars loaded (default disabled -> enabled in windows, 3 buttons registered once)
            env.loaded_plugins = { { name = "hyprbars" } }
            env.hl.config({ plugin = { hyprbars = { enabled = false } } })
            t.eq(profiles.apply("windows"), true)
            t.eq(env.hl.get_config("plugin.hyprbars.enabled"), true)
            t.eq(env.hl.get_config("plugin.hyprbars.bar_height"), 30)
            t.eq(#env.hyprbars_buttons, 3)
            t.eq(env.hyprbars_buttons[1].icon, "close")
            t.eq(env.hyprbars_buttons[2].icon, "maximize")
            t.eq(env.hyprbars_buttons[3].icon, "minimize")
            t.ok(env.hyprbars_buttons[1].action:find("window.close", 1, true) ~= nil)
            t.ok(env.hyprbars_buttons[2].action:find("window.fullscreen", 1, true) ~= nil)
            t.ok(env.hyprbars_buttons[3].action:find(".minimize(", 1, true) ~= nil)
            for _, button in ipairs(env.hyprbars_buttons) do
                t.ok(button.action:find("%w", 1, true) ~= nil, "acts on its own window")
            end
            local own1 = find_rule(env.window_rules, "muda-profile-windows-own-frame-1")
            local own2 = find_rule(env.window_rules, "muda-profile-windows-own-frame-2")
            t.ok(own1 ~= nil and own1.spec["hyprbars:no_bar"] == true and own1:is_enabled())
            t.ok(own2 ~= nil and own2.spec["hyprbars:no_bar"] == true and own2:is_enabled())

            -- Reset disables hyprbars and own-frame rules
            t.eq(profiles.reset(), true)
            t.eq(env.hl.get_config("plugin.hyprbars.enabled"), false)
            t.eq(own1:is_enabled(), false)
            t.eq(own2:is_enabled(), false)

            -- Re-applying windows must NOT duplicate the 3 buttons
            t.eq(profiles.apply("windows"), true)
            t.eq(env.hl.get_config("plugin.hyprbars.enabled"), true)
            t.eq(#env.hyprbars_buttons, 3)

            -- Switching accent_frame on/off re-applies look cleanly
            t.eq(profiles.apply("windows", nil, { mode = "light", accent = "#0067C0", accent_frame = true }), true)
            t.eq(env.hl.get_config("plugin.hyprbars.bar_color"), "rgb(0067C0)")
            t.eq(env.hl.get_config("general.col.active_border"), "rgb(0067C0)")

            t.eq(profiles.apply("windows", nil, { mode = "light", accent = "#0067C0", accent_frame = false }), true)
            t.eq(env.hl.get_config("plugin.hyprbars.bar_color"), "rgb(f3f3f3)")
            t.eq(env.hl.get_config("general.col.active_border"), "rgba(75757566)")
            t.eq(own1:is_enabled(), true)

            t.eq(profiles.reset(), true)
            t.eq(env.hl.get_config("plugin.hyprbars.enabled"), false)
        end)
    end)

    t.case("profiles: the windows style takes over keys and gives them back on reset", function()
        with_fresh_profiles(function(env)
            package.loaded["hyprland.keybinds"] = nil
            require("hyprland.keybinds")
            local profiles = load_profiles()

            local function on(key) -- enabled binds of a key
                local found = {}
                for _, b in ipairs(env.binds) do
                    if b.keys == key and b:is_enabled() then
                        found[#found + 1] = b
                    end
                end
                return found
            end

            local base = {}
            for _, key in ipairs({ "SUPER + left", "ALT + TAB", "SUPER + Z", "SUPER + X", "SUPER + D" }) do
                t.eq(#on(key), 1)
                base[key] = on(key)[1]
            end
            t.eq(#on("SUPER + A"), 0)

            t.eq(profiles.apply("windows"), true)
            for key, bind in pairs(base) do
                t.eq(#on(key), 1)
                t.ok(on(key)[1] ~= bind)
            end
            t.eq(#on("SUPER + A"), 1)

            t.eq(profiles.reset(), true)
            for key, bind in pairs(base) do
                t.eq(#on(key), 1)
                -- a bind that was off is made again: same action, new handle
                t.ok(on(key)[1].action == bind.action)
            end
            t.eq(#on("SUPER + A"), 0)
        end)
    end)

    t.case("keybinds: sharedinput submap exists with only emergency reset bind", function()
        with_fresh_minimize(function(env)
            package.loaded["hyprland.keybinds"] = nil
            require("hyprland.keybinds")

            local sm = env.submaps["sharedinput"]
            t.ok(sm ~= nil, "sharedinput submap must be defined")
            t.eq(#sm.binds, 1)
            t.eq(sm.binds[1].keys, "CTRL + ALT + SHIFT + Escape")
            t.eq(sm.binds[1].action.op, "submap")
            t.eq(sm.binds[1].action.args, "reset")
            t.eq(sm.binds[1].flags.locked, true)
        end)
    end)

    t.case("keybinds: lockFallback is bound to Ctrl+Shift+Escape with locked and non_consuming", function()
        with_fresh_minimize(function(env)
            package.loaded["hyprland.keybinds"] = nil
            require("hyprland.keybinds")

            local found = nil
            for _, b in ipairs(env.binds) do
                if b.keys == "CTRL + SHIFT + Escape" and b.flags and b.flags.locked and b.flags.non_consuming then
                    found = b
                    break
                end
            end
            t.ok(found ~= nil, "caelestia:lockFallback bind must exist")
            t.eq(type(found.action), "function")
            env:clear_dispatches()
            found.action()
            t.eq(#env.dispatches, 1)
            t.eq(env.dispatches[1].op, "global")
            t.eq(env.dispatches[1].args, "caelestia:lockFallback")
        end)
    end)

    t.case("lts: MUDA_RELEASE switches shell start/stop/restart commands in keybinds and execs", function()
        with_fresh_minimize(function(env)
            local exec_cmds = {}
            env.hl.exec_cmd = function(cmd)
                exec_cmds[#exec_cmds + 1] = cmd
            end

            local orig_getenv = os.getenv
            local fake_release = nil
            os.getenv = function(k)
                if k == "MUDA_RELEASE" then
                    return fake_release
                end
                return orig_getenv(k)
            end

            local ok, err = pcall(function()
                -- Without MUDA_RELEASE: default caelestia commands
                package.loaded["hyprland.keybinds"] = nil
                package.loaded["hyprland.execs"]    = nil
                require("hyprland.keybinds")
                require("hyprland.execs")
                env:emit("hyprland.start")

                local saw_caelestia_start, saw_caelestia_stop, saw_caelestia_restart = false, false, false
                for _, c in ipairs(exec_cmds) do
                    if c == "caelestia shell start -d" then saw_caelestia_start = true end
                end
                for _, b in ipairs(env.binds) do
                    if type(b.action) == "table" and b.action.op == "exec_cmd" then
                        if b.action.args == "caelestia shell stop" then saw_caelestia_stop = true end
                        if b.action.args == "caelestia shell restart -d" then saw_caelestia_restart = true end
                    end
                end
                t.eq(saw_caelestia_start, true)
                t.eq(saw_caelestia_stop, true)
                t.eq(saw_caelestia_restart, true)

                -- With MUDA_RELEASE: muda shell commands
                fake_release = "/tmp/fake-release"
                env.binds = {}
                exec_cmds = {}
                env:clear_listeners()
                package.loaded["hyprland.keybinds"] = nil
                package.loaded["hyprland.execs"]    = nil
                require("hyprland.keybinds")
                require("hyprland.execs")
                env:emit("hyprland.start")

                local saw_muda_start, saw_muda_stop, saw_muda_restart = false, false, false
                for _, c in ipairs(exec_cmds) do
                    if c == "muda shell start" then saw_muda_start = true end
                end
                for _, b in ipairs(env.binds) do
                    if type(b.action) == "table" and b.action.op == "exec_cmd" then
                        if b.action.args == "muda shell stop" then saw_muda_stop = true end
                        if b.action.args == "muda shell restart" then saw_muda_restart = true end
                    end
                end
                t.eq(saw_muda_start, true)
                t.eq(saw_muda_stop, true)
                t.eq(saw_muda_restart, true)
            end)

            os.getenv = orig_getenv
            if not ok then
                error(err, 0)
            end
        end)
    end)

    t.case("titlebar: minimize_at_cursor targets unfocused tiled window under cursor, not focused window", function()
        with_fresh_minimize(function(env)
            local dp1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080 })
            local ws1 = env:add_workspace({ id = 1, name = "1", monitor = dp1 })
            dp1.active_workspace = ws1
            env.hl.config({ general = { border_size = 1 } })

            -- Flush tiled windows side-by-side (gaps_in = 0); A is focused, B is unfocused
            local winA = env:add_window({
                address = "0xa001",
                workspace = ws1,
                monitor = dp1,
                floating = false,
                focus_history_id = 0,
                at = { x = 0, y = 30 },
                size = { x = 960, y = 1050 },
            })
            local winB = env:add_window({
                address = "0xa002",
                workspace = ws1,
                monitor = dp1,
                floating = false,
                focus_history_id = 1,
                at = { x = 960, y = 30 },
                size = { x = 960, y = 1050 },
            })
            env.active_window = winA

            local mod = require("hyprland.minimize")

            -- Click on B's title bar (y=15 is inside [0, 30) above B.at.y=30)
            env.cursor_pos = { x = 1880, y = 15 }
            t.eq(mod.minimize_at_cursor(30), true)
            t.eq(mod.is_minimized(winB), true)
            t.eq(mod.is_minimized(winA), false)

            -- Restore B, focus B, click right edge of A's bar (x=959): exact hit on A must beat padded hit on focused B
            t.eq(mod.restore(winB), true)
            winB.focus_history_id = 0
            winA.focus_history_id = 1
            env.active_window = winB
            env.cursor_pos = { x = 959, y = 15 }
            t.eq(mod.minimize_at_cursor(30), true)
            t.eq(mod.is_minimized(winA), true)
            t.eq(mod.is_minimized(winB), false)
        end)
    end)

    t.case("titlebar: stacked tiled, overlapping floating, second monitor, empty space, maximize and close", function()
        with_fresh_minimize(function(env)
            local dp1  = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080 })
            local hdmi = env:add_monitor({ name = "HDMI-A-1", x = 1920, y = 0, width = 1920, height = 1080 })
            local ws1  = env:add_workspace({ id = 1, name = "1", monitor = dp1 })
            local ws2  = env:add_workspace({ id = 2, name = "2", monitor = hdmi })
            dp1.active_workspace  = ws1
            hdmi.active_workspace = ws2
            env.hl.config({ general = { border_size = 2 } })

            -- Stacked tiled windows on DP-1: top focused, bottom unfocused
            local top_t = env:add_window({
                address = "0xb001",
                workspace = ws1,
                monitor = dp1,
                floating = false,
                focus_history_id = 0,
                at = { x = 0, y = 30 },
                size = { x = 1920, y = 510 },
            })
            local bot_t = env:add_window({
                address = "0xb002",
                workspace = ws1,
                monitor = dp1,
                floating = false,
                focus_history_id = 2,
                at = { x = 0, y = 570 },
                size = { x = 1920, y = 510 },
            })
            -- Floating unfocused window overlapping top_t
            local flt = env:add_window({
                address = "0xb003",
                workspace = ws1,
                monitor = dp1,
                floating = true,
                focus_history_id = 3,
                at = { x = 400, y = 230 },
                size = { x = 600, y = 400 },
            })
            -- Unfocused window on second monitor
            local mon2_w = env:add_window({
                address = "0xb004",
                workspace = ws2,
                monitor = hdmi,
                floating = true,
                focus_history_id = 4,
                at = { x = 2100, y = 200 },
                size = { x = 500, y = 400 },
            })
            env.active_window  = top_t
            env.active_monitor = dp1

            local mod = require("hyprland.minimize")

            -- Cursor on floating window's title bar (overlapping top_t body) picks flt
            env.cursor_pos = { x = 950, y = 215 }
            t.eq(mod.window_at_cursor(30), flt)
            t.eq(mod.minimize_at_cursor(30), true)
            t.eq(mod.is_minimized(flt), true)
            t.eq(mod.is_minimized(top_t), false)

            -- Cursor on bottom tiled window's title bar (540..570) picks bot_t
            env.cursor_pos = { x = 1800, y = 550 }
            t.eq(mod.window_at_cursor(30), bot_t)
            env:clear_dispatches()
            t.eq(mod.maximize_at_cursor(30), true)
            t.eq(env.dispatches[1].op, "window.fullscreen")
            t.eq(env.dispatches[1].args.mode, "maximized")
            t.eq(env.dispatches[1].args.window, bot_t)

            -- Cursor on second monitor's window title bar picks mon2_w even while DP-1 is focused
            env.cursor_pos = { x = 2550, y = 185 }
            t.eq(mod.window_at_cursor(30), mon2_w)
            env:clear_dispatches()
            t.eq(mod.close_at_cursor(30), true)
            t.eq(env.dispatches[1].op, "window.close")
            t.eq(env.dispatches[1].args.window, mon2_w)

            -- Cursor over empty space on HDMI-A-1 returns false and does not touch focused top_t
            env.cursor_pos = { x = 3500, y = 900 }
            env:clear_dispatches()
            t.eq(mod.minimize_at_cursor(30), false)
            t.eq(mod.close_at_cursor(30), false)
            t.eq(#env.dispatches, 0)
            t.eq(mod.is_minimized(top_t), false)
        end)
    end)

    t.case("env: picks first installed Qt6 platformtheme and prepends muda apps XDG overlays", function()
        with_fresh_minimize(function(env)
            local orig_getenv = os.getenv
            local fake_env = {
                HOME = "/tmp/muda-home",
                XDG_DATA_HOME = "/tmp/muda-data",
                XDG_DATA_DIRS = "/usr/local/share:/usr/share",
                XDG_CONFIG_DIRS = "/etc/xdg",
            }
            os.getenv = function(k)
                if fake_env[k] ~= nil then
                    return fake_env[k]
                end
                return orig_getenv(k)
            end

            local ok, err = pcall(function()
                package.loaded["hyprland.env"] = nil
                local env_mod = require("hyprland.env")

                -- Priority order: qtengine -> kde -> qt6ct -> nil
                local dirs = { "/fake/platformthemes" }
                t.eq(env_mod.pick_qt_platformtheme(function(p)
                    return p == "/fake/platformthemes/libqtengine.so" or p == "/fake/platformthemes/KDEPlasmaPlatformTheme6.so"
                end, dirs), "qtengine")
                t.eq(env_mod.pick_qt_platformtheme(function(p)
                    return p == "/fake/platformthemes/KDEPlasmaPlatformTheme6.so" or p == "/fake/platformthemes/libqt6ct.so"
                end, dirs), "kde")
                t.eq(env_mod.pick_qt_platformtheme(function(p)
                    return p == "/fake/platformthemes/libqt6ct.so"
                end, dirs), "qt6ct")
                t.eq(env_mod.pick_qt_platformtheme(function() return false end, dirs), nil)

                -- XDG_DATA_DIRS and XDG_CONFIG_DIRS prepend without duplicating
                t.eq(env.env_vars.XDG_DATA_DIRS, "/tmp/muda-data/muda/apps/current:/tmp/muda-data/muda/current/modules/apps/own:/usr/local/share:/usr/share")
                t.eq(env.env_vars.XDG_CONFIG_DIRS, "/tmp/muda-data/muda/apps/current/xdg-config:/tmp/muda-data/muda/current/themes:/etc/xdg")
                t.eq(env_mod.prepend_xdg_dir("/a", "/b:/a:/c", "/d"), "/a:/b:/c")
                t.eq(env_mod.prepend_xdg_dir("/a", "", "/usr/share"), "/a:/usr/share")
                local menus = function(...)
                    local have = {}
                    for _, p in ipairs({ ... }) do have[p] = true end
                    return function(p) return have[p] end
                end
                t.eq(env_mod.pick_menu_prefix(menus("/etc/xdg/menus/arch-applications.menu", "/etc/xdg/menus/plasma-applications.menu"), ""), "plasma-")
                t.eq(env_mod.pick_menu_prefix(menus("/x/menus/arch-applications.menu"), "/etc/xdg:/x"), "arch-")
                t.eq(env_mod.pick_menu_prefix(menus("/etc/xdg/menus/applications.menu", "/etc/xdg/menus/plasma-applications.menu"), ""), nil)
                t.eq(env_mod.pick_menu_prefix(menus(), ""), nil)
            end)

            os.getenv = orig_getenv
            if not ok then
                error(err, 0)
            end
        end)
    end)
end

return { run = run }
