-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Windows of programs in the `windows` style: values only, what they do is in hypr/hyprland
-- (profiles.lua, frame.lua, titlebars.lua, floating.lua, snap.lua, windows_keys.lua).
-- Measured on real captures, docs/reviews/windows-fidelity.md, "Window frame".

local BORDER = "rgba(75757566)"

-- 31 px in Windows at 100 %, the top one being the border
local TITLEBAR_HEIGHT = 30

return {
    titlebar_height = TITLEBAR_HEIGHT,
    loose_windows   = { gap = 4, titlebar_height = TITLEBAR_HEIGHT },
    keys            = "windows",

    frame = {
        style           = "windows",
        follows_choices = true,
        menu            = true,
        close_hover     = "rgb(c42b1c)",
        dark = {
            border          = BORDER,
            border_active   = BORDER,
            bar             = "rgb(202020)",
            text            = "rgb(ffffff)",
            text_inactive   = "rgb(797979)",
            hover           = "rgba(ffffff0f)",
            shadow          = "rgba(0000003b)",
            shadow_inactive = "rgba(00000033)",
        },
        light = {
            border          = BORDER,
            border_active   = BORDER,
            bar             = "rgb(f3f3f3)",
            text            = "rgb(000000)",
            text_inactive   = "rgb(9b9b9b)",
            hover           = "rgba(0000000f)",
            shadow          = "rgba(0000002a)",
            shadow_inactive = "rgba(0000001a)",
        },
        bar = {
            bar_height    = TITLEBAR_HEIGHT,
            button_width  = 46,
            icon_size     = 16,
            bar_text_size = 12,
            bar_text_font = "Selawik,Noto Sans", -- not "Segoe UI": fontconfig turns it into Inter
            edges         = true,
            own_frames    = true,
            move_cursor   = "left_ptr",
        },
        own_frame = {
            { class = "^muda-(services|store|calculator|notepad|properties|system|disk-management)$" },
            { tag = "muda-own-frame" }, -- modules/terminal/kitty/windows_tabs.py
        },
    },

    -- Never xray on a layer that is always there, as the bar is: while one is mapped, every picture of a film
    -- makes Hyprland blur the whole screen (m_blurFBDirty, GLRenderer::preRender).
    glass = {
        {
            bar  = "on",
            rule = {
                name         = "muda-profile-windows-bar-blur",
                match        = { namespace = "^muda-(proto-)?bar-windows$" },
                blur         = true,
                blur_popups  = true,
                xray         = false,
                ignore_alpha = 0.5,
            },
        },
        {
            bar  = "low",
            rule = {
                name         = "muda-profile-windows-bar-blur-low",
                match        = { namespace = "^muda-(proto-)?bar-windows$" },
                blur         = true,
                blur_popups  = false, -- their soft shadow would be blurred too
                xray         = false,
                ignore_alpha = 0.02,
            },
        },
        {
            rule = {
                name         = "muda-profile-windows-mica",
                match        = { namespace = "^muda-(proto-)?(widgets|launcher)-windows$" },
                blur         = true,
                blur_popups  = true,
                xray         = true,
                ignore_alpha = 0.5,
            },
        },
        {
            rule = {
                name         = "muda-profile-windows-acrylic",
                match        = { namespace = "^(muda-(proto-)?((osd|notifications-popup|quickSettings|notifications|altTab|clipboard|shortcuts|emoji|layouts|project|magnifier)-windows|desktop-menu)|muda-fallback-notifs)$" },
                blur         = true,
                blur_popups  = true,
                xray         = false,
                ignore_alpha = 0.5,
            },
        },
    },

    config = {
        debug = {
            damage_tracking = 2,
            vfr             = true,
        },
        render = {
            direct_scanout = 1,
        },
        -- The pointer stays where the hand left it, and a window is in use when it is clicked, not when
        -- the pointer passes over it; the wheel still turns what lies under the pointer
        cursor = { no_warps = true },
        -- The place where a maximized window is taken stays under the pointer
        binds  = { drag_center_window = false },
        input  = { follow_mouse = 2, float_switch_override_focus = 0 },
        general = {
            gaps_in                = 2,
            gaps_out               = 4,
            gaps_workspaces        = 0,
            resize_on_border       = true,
            extend_border_grab_area = 8,
        },
        decoration = {
            rounding_power   = 2,
            active_opacity   = 1.0,
            inactive_opacity = 1.0,
            blur             = {
                xray               = false,
                new_optimizations  = true,
                ignore_opacity     = true,
                popups_ignorealpha = 0.5,
                vibrancy           = 0.25,
                vibrancy_darkness  = 0.0,
                noise              = 0.02,
                contrast           = 1.0,
                brightness         = 1.0,
            },
            -- Only seen without the plugin
            shadow           = {
                range          = 16,
                render_power   = 3,
                offset         = "0 4",
            },
        },
    },

    curves = {
        { name = "winFluentDecel", spec = { type = "bezier", points = { { 0.0, 0.0 }, { 0.0, 1.0 } } } },
        { name = "winClose",       spec = { type = "bezier", points = { { 0.2, 0.4 }, { 0.6, 1.0 } } } },
    },

    -- Durations and what was measured: docs/MOTION.md
    animations = {
        { leaf = "windowsIn",        enabled = true,  speed = 2.5,  bezier = "winFluentDecel", style = "popin 83%" },
        { leaf = "windowsOut",       enabled = true,  speed = 1.2,  bezier = "winClose", style = "popin 90%" },
        { leaf = "windowsMove",      enabled = true,  speed = 2.5,  bezier = "winFluentDecel" },
        { leaf = "fadeIn",           enabled = true,  speed = 0.83, bezier = "default" },
        { leaf = "fadeOut",          enabled = true,  speed = 1.2,  bezier = "winClose" },
        { leaf = "fade",             enabled = true,  speed = 2.5,  bezier = "winFluentDecel" },
        { leaf = "fadeDim",          enabled = true,  speed = 1.67, bezier = "winFluentDecel" },
        { leaf = "border",           enabled = true,  speed = 1.67, bezier = "winFluentDecel" },
        { leaf = "workspaces",       enabled = true,  speed = 2.5,  bezier = "winFluentDecel", style = "slide" },
        { leaf = "specialWorkspace", enabled = true,  speed = 2.5,  bezier = "winFluentDecel", style = "slidefadevert 18%" },
        { leaf = "layersIn",         enabled = false, speed = 1,    bezier = "winFluentDecel" },
        { leaf = "layersOut",        enabled = false, speed = 1,    bezier = "winClose" },
        { leaf = "fadeLayers",       enabled = false, speed = 1,    bezier = "winFluentDecel" },
    },

    window_rules = {
        -- Override Caelestia's 0.95 default opacity rule while undercover.
        {
            name    = "muda-profile-windows-opaque",
            match   = { fullscreen = false },
            opacity = "1.0 override",
        },
        -- Maximised: the window touches the edges, without corners, border or shadow.
        {
            name        = "muda-profile-windows-maximized",
            match       = { fullscreen_state_internal = 1 },
            rounding    = 0,
            border_size = 0,
            no_shadow   = true,
        },
        -- kitty stores "maximized" from any window it had and opens so again, https://sw.kovidgoyal.net/kitty/conf/#opt-kitty.remember_window_size
        {
            name           = "muda-profile-windows-terminal-size",
            match          = { class = "kitty" },
            suppress_event = "maximize",
        },
        -- Snapped (tagged by hyprland/snap.lua): square corners, the border stays.
        {
            name     = "muda-profile-windows-snapped",
            match    = { tag = "muda-snapped" },
            rounding = 0,
        },
    },

    workspace_rules = {
        -- Tighten Caelestia's single-window outer gaps while in Windows profile.
        { workspace = "w[tv1]s[false]", gaps_out = 0 },
        { workspace = "f[1]s[false]",   gaps_out = 0 },
    },

    layer_rules = {
        -- The shell moves its panels itself
        {
            name    = "muda-profile-windows-no-anim",
            match   = { namespace = "^muda-.*" },
            no_anim = true,
        },
    },
}
