-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Hyprland profile for the `nothing` skin: hairline frames, the corner of the panels,
-- opaque windows and a slim title bar with the app's name in the dot font.
-- Title bars come from the optional hyprbars plugin with plugins/hyprbars/patches.

local decoration = require("hyprland.decoration")

local MODULES = os.getenv("MUDA_MODULES_ROOT")
    or (debug.getinfo(1, "S").source:match("^@(.+)/profiles/[^/]+$") or ".") .. "/../modules"

local TITLEBAR_HEIGHT = 26

-- Who draws its own frame without telling, as in windows.lua
local OWN_FRAME = {
    { class = "^org\\.quickshell$" },
    { class = "^muda-task-manager$" },
    { class = "^(steam|Spotify|spotify|discord|vesktop|equibop|code|Code|chromium|Chromium|google-chrome|Google-chrome|brave-browser|Brave-browser|vivaldi-stable|Vivaldi-stable|firefox)$", xwayland = true },
}

local ACTION = {
    close    = [[hyprctl eval 'hl.dispatch(hl.dsp.window.close({ window = "address:%w" }))']],
    maximize = [[hyprctl eval 'hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", window = "address:%w" }))']],
    minimize = [[hyprctl eval 'require("hyprland.minimize").minimize("%w")']],
}

-- The grey steps of prototype/profiles/styles/nothing/GlyphPalette.qml
local FRAME = {
    dark = {
        border          = "rgb(2a2a2a)",
        border_active   = "rgb(5a5a5a)",
        bar             = "rgb(000000)",
        text            = "rgb(f2f2f2)",
        text_inactive   = "rgb(8c8c8c)",
        hover           = "rgb(2a2a2a)",
        shadow          = "rgba(00000066)",
        shadow_inactive = "rgba(00000033)",
    },
    light = {
        border          = "rgb(d0d0d0)",
        border_active   = "rgb(8c8c8c)",
        bar             = "rgb(f5f5f5)",
        text            = "rgb(0b0b0b)",
        text_inactive   = "rgb(6e6e6e)",
        hover           = "rgb(d9d9d9)",
        shadow          = "rgba(00000014)",
        shadow_inactive = "rgba(0000000d)",
    },
}

-- "org.kde.kwrite" -> "kwrite", for apps without a name in the apps module
local function plain_name(class)
    return (tostring(class or ""):match("([^.]+)$") or "")
end

local NO_SHADOW = "rgba(00000000)"

-- Colours of borders and title bars, see windows.lua
local function paint(ctx)
    local look    = FRAME[ctx.look and ctx.look.mode] or FRAME.dark
    local reduced = decoration.is_reduced_effects(ctx.look)
    ctx.set_config({
        general    = { col = { active_border = look.border_active, inactive_border = look.border } },
        decoration = {
            blur   = { enabled = false, popups = false },
            shadow = { color = look.shadow, color_inactive = look.shadow_inactive },
        },
    })

    -- A build without our patches would draw something else: rather no bar at all
    local hb = hl.plugin and hl.plugin.hyprbars
    if not ctx.has_plugin("hyprbars") or not hb or type(hb.set_icon) ~= "function" then
        pcall(ctx.set_config, { decoration = { shadow = { enabled = not reduced } } })
        return false
    end

    pcall(ctx.set_config, { decoration = { shadow = { enabled = false } } }) -- the plugin draws it

    return (pcall(ctx.set_config, { plugin = { hyprbars = {
        enabled                    = true,
        fluent                     = true,
        dots                       = true,
        buttons_on_hover           = true,
        bar_height                 = TITLEBAR_HEIGHT,
        bar_color                  = look.bar,
        bar_color_inactive         = look.bar,
        col                        = {
            text            = look.text,
            text_inactive   = look.text_inactive,
            button_hover    = look.hover,
            close_hover     = "rgb(d71921)",
            shadow          = reduced and NO_SHADOW or look.shadow,
            shadow_inactive = reduced and NO_SHADOW or look.shadow_inactive,
        },
        bar_text_size              = 14, -- the dots of Ndot fall on whole pixels
        bar_text_font              = "Doto,Ndot 55,Ndot55Caps,Space Mono,monospace",
        bar_text_weight            = "normal",
        bar_title_enabled          = true,
        bar_buttons_alignment      = "right",
        bar_part_of_window         = true,
        bar_precedence_over_border = true,
        on_double_click            = ACTION.maximize,
        on_right_click             = "",
    } } }))
end

return {
    titlebar_height = TITLEBAR_HEIGHT,
    restyle         = paint,

    config = {
        debug = {
            damage_tracking = 2,
            vfr             = true,
        },
        render = {
            direct_scanout = 1,
        },
        general = {
            border_size             = 1,
            resize_on_border        = true,
            extend_border_grab_area = 8,
        },
        decoration = {
            rounding         = 14,
            rounding_power   = 2,
            active_opacity   = 1.0,
            inactive_opacity = 1.0,
            -- Nothing panels are opaque monochrome; disable compositor blur completely.
            blur             = {
                enabled = false,
                popups  = false,
            },
            shadow           = {
                enabled      = true,
                range        = 10,
                render_power = 3,
            },
        },
    },

    animations = {
        { leaf = "layersIn",   enabled = false, speed = 1, bezier = "emphasizedDecel" },
        { leaf = "layersOut",  enabled = false, speed = 1, bezier = "emphasizedAccel" },
        { leaf = "fadeLayers", enabled = false, speed = 1, bezier = "standard" },
    },

    layer_rules = {
        {
            name    = "muda-profile-nothing-no-anim",
            match   = { namespace = "^muda-.*" },
            no_anim = true,
        },
    },

    window_rules = {
        -- Caelestia makes every window 95 % opaque, which turns black into grey
        {
            name    = "muda-profile-nothing-opaque",
            match   = { fullscreen = false },
            opacity = "1.0 override",
        },
        {
            name        = "muda-profile-nothing-maximized",
            match       = { fullscreen_state_internal = 1 },
            rounding    = 0,
            border_size = 0,
            no_shadow   = true,
        },
    },

    apply = function(ctx)
        ctx.state.unsub_deco = decoration.on_change(function()
            if not ctx.state.gone then
                paint(ctx)
            end
        end)

        if ctx.replace_bind then
            for _, key in ipairs(require("hyprland.windows_keys").shared()) do
                ctx.replace_bind(key[1], key[2], key[3], key[4])
            end
            ctx.replace_bind("SUPER + SHIFT + D", hl.dsp.event("muda-shell>>toggle>>deck"), nil, "System|Deck: clock, weather, load, network and music")
        end

        if not paint(ctx) then
            return
        end
        local hb = hl.plugin.hyprbars
        ctx.state.hyprbars_applied = true

        -- One button list for all styles, see windows.lua
        if type(hb.add_button) == "function" and _G._muda_hyprbars_buttons_for ~= hb then
            local all_ok = true
            for _, name in ipairs({ "close", "maximize", "minimize" }) do
                if not pcall(hb.add_button, {
                    bg_color = "rgba(00000000)",
                    fg_color = "rgb(ffffff)",
                    size     = 10,
                    icon     = name,
                    action   = ACTION[name],
                }) then
                    all_ok = false
                end
            end
            if all_ok then
                _G._muda_hyprbars_buttons_for = hb
            end
        end

        for i, match in ipairs(OWN_FRAME) do
            pcall(ctx.add_window_rule, {
                name                = "muda-profile-nothing-own-frame-" .. i,
                match               = match,
                ["hyprbars:no_bar"] = true,
            }, "own-frame-" .. i)
        end

        local ok_apps, apps = pcall(function()
            return dofile(MODULES .. "/apps/identity.lua").load("nothing", MODULES)
        end)
        local function identify(win)
            if not win then
                return
            end
            local name = ""
            if ok_apps then
                pcall(function() name = apps.resolve(win.class).name or "" end)
            end
            if name == "" then
                name = plain_name(win.class)
            end
            if name == "" then
                name = tostring(win.title or "")
            end
            pcall(hb.set_title, win, name:upper())
        end
        for _, win in ipairs(hl.get_windows and hl.get_windows() or {}) do
            identify(win)
        end
        for _, event in ipairs({ "window.open", "window.class" }) do
            ctx.on(event, identify)
        end
    end,

    undo = function(ctx)
        ctx.state.gone = true
        if ctx.state.unsub_deco then
            ctx.state.unsub_deco()
            ctx.state.unsub_deco = nil
        end
        if ctx.state.hyprbars_applied and ctx.has_plugin("hyprbars") then
            local hb = hl.plugin.hyprbars
            for _, win in ipairs(hl.get_windows and hl.get_windows() or {}) do
                pcall(hb.set_title, win, nil)
            end
            pcall(hl.config, { plugin = { hyprbars = { enabled = false, dots = false, buttons_on_hover = false } } })
        end
    end,
}
