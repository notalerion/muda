-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Windows of programs in the `nothing` style: hairline frames, the corner of the panels, opaque
-- windows and a slim title bar with the program's name in the dot font. Values only, see windows.lua.

local TITLEBAR_HEIGHT = 26

return {
    titlebar_height = TITLEBAR_HEIGHT,
    keys            = "shared",
    keybinds        = {
        {
            key    = "SUPER + SHIFT + D",
            action = hl.dsp.event("muda-shell>>toggle>>deck"),
            about  = "System|Deck: clock, weather, load, network and music",
        },
    },

    -- The grey steps of prototype/profiles/styles/nothing/GlyphPalette.qml
    frame = {
        style       = "nothing",
        names_only  = true,
        close_hover = "rgb(d71921)",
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
        bar = {
            dot_glyphs       = true,
            button_width     = 24,
            button_margin    = 8,
            button_plate     = 18,
            icon_size        = 0,
            content_padding  = 14,
            title_drop       = 1,
            buttons_on_hover = true,
            bar_height       = TITLEBAR_HEIGHT,
            bar_text_size    = 14, -- the dots of Ndot fall on whole pixels
            bar_text_font    = "Doto,Ndot 55,Ndot55Caps,Space Mono,monospace",
            bar_text_weight  = "normal",
        },
        own_frame = {
            { class = "^muda-(properties|system|calculator|notepad)$" },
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

    curves = {
        { name = "nothingClose", spec = { type = "bezier", points = { { 0.215, 0.61 }, { 0.355, 1 } } } },
    },

    animations = {
        { leaf = "windowsOut", enabled = true,  speed = 1.2, bezier = "nothingClose", style = "popin 96%" },
        { leaf = "fadeOut",    enabled = true,  speed = 1.2, bezier = "nothingClose" },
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
}
