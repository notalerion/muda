-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Hyprland profile for the `windows` undercover skin.
-- Frame measured on real captures (docs/reviews/windows-fidelity.md, "Window frame"):
-- 1 px border, 8 px corners, soft shadow, 31 px caption including the border.
-- Title bars come from the optional hyprbars plugin with plugins/hyprbars/patches.

local decoration = require("hyprland.decoration")
local floating   = require("hyprland.floating")
local snap       = require("hyprland.snap")
local displays   = require("hyprland.displays")
local icons      = require("hyprland.icons")

local MODULES = os.getenv("MUDA_MODULES_ROOT")
    or (debug.getinfo(1, "S").source:match("^@(.+)/profiles/[^/]+$") or ".") .. "/../modules"

-- 31 px in Windows at 100 % (measured), the top one being the border
local TITLEBAR_HEIGHT = 30

-- Wayland windows say themselves whether they draw their own frame, and the
-- plugin asks them. Listed here is only who does not tell: our own settings
-- window, and X11 apps, where Hyprland has no way to know.
local OWN_FRAME = {
    { class = "^org\\.quickshell$" },
    { class = "^muda-task-manager$" },
    { class = "^muda-services$" },
    { class = "^muda-store$" },
    { class = "^muda-(calculator|notepad|properties)$" }, -- modules/twins
    { tag = "muda-own-frame" },                                   -- kitty with its tabs in the title row (modules/terminal)
    { class = "^(steam|Spotify|spotify|discord|vesktop|equibop|code|Code|chromium|Chromium|google-chrome|Google-chrome|brave-browser|Brave-browser|vivaldi-stable|Vivaldi-stable|firefox)$", xwayland = true },
}

local ACTION = {
    close    = [[hyprctl eval 'hl.dispatch(hl.dsp.window.close({ window = "address:%w" }))']],
    maximize = [[hyprctl eval 'hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", window = "address:%w" }))']],
    minimize = [[hyprctl eval 'require("hyprland.minimize").minimize("%w")']],
    menu     = [[hyprctl eval 'require("hyprland.window_menu").open("%w")']],
}

local FRAME = {
    dark = {
        bar            = "rgb(202020)",
        text           = "rgb(ffffff)",
        text_inactive  = "rgb(797979)",
        hover          = "rgba(ffffff0f)",
        shadow         = "rgba(0000003b)",
        shadow_inactive = "rgba(00000033)",
    },
    light = {
        bar            = "rgb(f3f3f3)",
        text           = "rgb(000000)",
        text_inactive  = "rgb(9b9b9b)",
        hover          = "rgba(0000000f)",
        shadow         = "rgba(0000002a)",
        shadow_inactive = "rgba(0000001a)",
    },
}

-- Non-fullscreen translucent shell layers only:
-- - Never xray on a layer that is always there: while one is mapped, every picture of a widget or a film
--   makes Hyprland draw and blur the whole screen (m_blurFBDirty, GLRenderer::preRender). The taskbar (`bar`)
--   blurs only its own strip; windows end above it, so the picture is the same. The shell says
--   how it is blurred, from the look the user chose for it (shell/profiles/services/taskbar.qml).
-- - The `widgets` card uses xray (wallpaper-only, like Windows 11 Mica) for as long as it is open.
-- - Exact-sized card overlays (`osd`, `notifications-popup`, `fallback-notifs`, and card-sized
--   `quickSettings`, `notifications`, `altTab` whose click-catchers are separate `*-backdrop-*` layers)
--   use live Acrylic blur.
-- - `launcher`, `clipboard`, `desktop-menu` and the panels of keys (WKeyPanel) span the screen; ignore_alpha leaves all but their card alone.
--   The `*-backdrop-*` layers get no blur.
-- - Opaque layers (`power`, `taskView`, `run`, `wallpaper`, `snap`, `titlebar-menu`, `polkit`) get no blur.
local MUDA_BAR_NAMESPACE    = "^muda-(proto-)?bar-windows$"
local MUDA_WIDGETS_NAMESPACE = "^muda-(proto-)?widgets-windows$"
local MUDA_FLYOUT_NAMESPACE = "^(muda-(proto-)?(osd|notifications-popup|quickSettings|notifications|altTab)-windows|muda-fallback-notifs)$"
local MUDA_CARD_SPECS       = {
    { slot = "launcher",      xray = true  },
    { slot = "clipboard",     xray = false },
    { slot = "desktop-menu",  xray = false, ending = "" },
    { slot = "shortcuts",     xray = false },
    { slot = "emoji",         xray = false },
    { slot = "layouts",       xray = false },
    { slot = "project",       xray = false },
    { slot = "magnifier",     xray = false },
}
local MUDA_LAYER_NAMESPACE  = "^muda-.*"

-- "on": behind what is more than half opaque; "low": also behind a weak colour; "off": not at all
local function sync_bar_blur(ctx, reduced)
    local mode = reduced and "off" or _G._muda_bar_blur or "on"
    for name, handle in pairs(ctx.state.bar_blur_rules or {}) do
        if handle and handle.set_enabled then
            pcall(handle.set_enabled, handle, name == mode)
        end
    end
end

local function sync_card_blur_rules(ctx, reduced)
    for _, handle in ipairs(ctx.state.card_blur_rules or {}) do
        if handle and handle.set_enabled then
            pcall(handle.set_enabled, handle, not reduced)
        end
    end
end

-- The same grey, 40 %, with and without focus, dark and light
local BORDER = "rgba(75757566)"
local NO_SHADOW = "rgba(00000000)"

-- A grey "rgb(rrggbb)" or "rgba(rrggbbaa)" towards the hue of the accent, lightness kept (shell/pieces/Tint.js)
local function tinted(colour, accent, amount)
    local head, grey, alpha = colour:match("^(rgba?%()(%x%x)%x%x%x%x(%x*%))$")
    local r, g, b = tostring(accent):match("^#(%x%x)(%x%x)(%x%x)$")
    if not head or not r or (amount or 0) <= 0 then
        return colour
    end
    r, g, b = tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
    local max, min = math.max(r, g, b), math.min(r, g, b)
    local d = max - min
    local h = 0
    if d > 0 then
        h = max == r and ((g - b) / d) % 6 or max == g and (b - r) / d + 2 or (r - g) / d + 4
    end
    local s = d == 0 and 0 or d / (1 - math.abs(max + min - 1))
    local light = tonumber(grey, 16) / 255
    local c = (1 - math.abs(2 * light - 1)) * (amount / 100) * math.min(1, s * 3)
    local x = c * (1 - math.abs(h % 2 - 1))
    local rgb = ({ { c, x, 0 }, { x, c, 0 }, { 0, c, x }, { 0, x, c }, { x, 0, c }, { c, 0, x } })[math.floor(h) % 6 + 1]
    local m = light - c / 2
    local function byte(v)
        return math.floor((v + m) * 255 + 0.5)
    end
    return head .. string.format("%02x%02x%02x", byte(rgb[1]), byte(rgb[2]), byte(rgb[3])) .. alpha
end

local SOFTNESS = { light = { 6, 2 }, normal = { 10, 3 }, strong = { 14, 4 } }
local CORNERS  = { round = 8, small = 4, square = 0 }

-- "See-through" of other programs, in steps: a rule cannot change, so each step is one of its own
local function sync_fade(ctx, reduced)
    local want = not reduced and ctx.look and ctx.look.blur and tonumber(ctx.look.fade) or 0
    want = math.max(0, math.min(40, math.floor(want / 5 + 0.5) * 5))
    ctx.state.fades = ctx.state.fades or {}
    if want > 0 and not ctx.state.fades[want] then
        ctx.state.fades[want] = ctx.add_window_rule({
            name    = "muda-profile-windows-fade-" .. want,
            -- Not what draws its own glass, and nothing that shows pictures or films
            match   = { fullscreen = false, class = "negative:^(org\\.quickshell|muda-.*|kitty|mpv|vlc|imv|gimp.*|krita|org\\.kde\\.(gwenview|kdenlive)|com\\.obsproject\\.Studio|steam_app_.*)$" },
            opacity = string.format("%.2f override", 1 - want / 100),
        }, "fade-" .. want)
    end
    for step, rule in pairs(ctx.state.fades) do
        if rule and rule.set_enabled then
            pcall(rule.set_enabled, rule, step == want)
        end
    end
end

local function knows_edges()
    local hb = hl.plugin and hl.plugin.hyprbars
    return hb ~= nil and type(hb.set_own_buttons) == "function"
end

-- Colours of borders, title bars, blur and shadows. Alone when only the look changes: windows stay where they are.
-- true when the title bars are there
local function paint(ctx)
    local look    = FRAME[ctx.look and ctx.look.mode] or FRAME.dark
    local reduced = decoration.is_reduced_effects(ctx.look)
    -- Windows setting "Show accent colour on title bars and window borders", off by default
    local accent  = ctx.look and ctx.look.accent_frame and ctx.look.accent or nil
    local fill    = accent and "rgb(" .. accent:sub(2) .. ")"
    local function surface(colour)
        return tinted(colour, ctx.look and ctx.look.accent, ctx.look and ctx.look.tint)
    end
    local own      = ctx.look or {}
    local soft     = SOFTNESS[own.softness] or SOFTNESS.normal
    local shadows  = not reduced and own.shadow ~= false
    pcall(ctx.set_config, {
        general = {
            border_size = own.border == false and 0 or 1,
            col         = { active_border = fill or surface(BORDER) },
        },
        decoration = {
            rounding = CORNERS[own.corners] or CORNERS.round,
            blur = {
                enabled = not reduced,
                popups  = not reduced,
                size    = soft[1],
                passes  = soft[2],
            },
        },
    })
    sync_fade(ctx, reduced)
    sync_bar_blur(ctx, reduced)
    if ctx.state.widgets_blur_rule and ctx.state.widgets_blur_rule.set_enabled then
        pcall(ctx.state.widgets_blur_rule.set_enabled, ctx.state.widgets_blur_rule, not reduced)
    end
    if ctx.state.flyout_blur_rule and ctx.state.flyout_blur_rule.set_enabled then
        pcall(ctx.state.flyout_blur_rule.set_enabled, ctx.state.flyout_blur_rule, not reduced)
    end
    sync_card_blur_rules(ctx, reduced)

    -- A build without our patches would draw round buttons: rather no bar at all
    local hb = hl.plugin and hl.plugin.hyprbars
    if not ctx.has_plugin("hyprbars") or not hb or type(hb.set_icon) ~= "function" then
        pcall(ctx.set_config, { decoration = { shadow = { enabled = shadows } } })
        return false
    end

    pcall(ctx.set_config, { decoration = { shadow = { enabled = false } } })

    local config = {
        enabled                    = true,
        fluent                     = true,
        bar_height                 = TITLEBAR_HEIGHT,
        bar_color                  = surface(look.bar),
        bar_color_inactive         = surface(look.bar),
        col                        = {
            text            = look.text,
            text_inactive   = look.text_inactive,
            button_hover    = look.hover,
            close_hover     = "rgb(c42b1c)",
            shadow          = shadows and look.shadow or NO_SHADOW,
            shadow_inactive = shadows and look.shadow_inactive or NO_SHADOW,
        },
        bar_text_size              = 12,
        bar_text_font              = "Selawik,Noto Sans", -- not "Segoe UI": fontconfig turns it into Inter
        bar_title_enabled          = true,
        bar_buttons_alignment      = "right",
        bar_part_of_window         = true,
        bar_precedence_over_border = true,
        on_double_click            = ACTION.maximize,
        on_right_click             = ACTION.menu,
    }
    if accent then
        config.bar_color = fill
        -- Black or white text, whichever can be read on it
        local r, g, b = accent:match("^#(%x%x)(%x%x)(%x%x)$")
        local function lin(v)
            v = tonumber(v, 16) / 255
            return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
        end
        local light = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
        config.col.text = light > 0.179 and "rgb(000000)" or "rgb(ffffff)"
    end
    if not pcall(ctx.set_config, { plugin = { hyprbars = config } }) then
        return false
    end
    -- The plugin shows the arrows itself: Hyprland's do not know the title bar
    if knows_edges() and pcall(ctx.set_config, { plugin = { hyprbars = { edges = true, move_cursor = "left_ptr" } } }) then
        pcall(ctx.set_config, { general = { hover_icon_on_border = false } })
    end
    return true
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
            border_size            = 1,
            resize_on_border       = true,
            extend_border_grab_area = 8,
            hover_icon_on_border   = true,
            col                    = {
                active_border   = BORDER,
                inactive_border = BORDER,
            },
        },
        decoration = {
            rounding         = 8,
            rounding_power   = 2,
            active_opacity   = 1.0,
            inactive_opacity = 1.0,
            blur             = {
                -- Approximates WinUI 3 Acrylic (microsoft/microsoft-ui-xaml, MIT) for less cost:
                -- size 10 x 3 Dual-Kawase passes matches ~30 px Gaussian spread with 25 % fewer
                -- render passes and half the damage expansion radius of 6 x 4.
                enabled            = true,
                xray               = false,
                new_optimizations  = true,
                ignore_opacity     = true,
                popups             = true,
                popups_ignorealpha = 0.5,
                size               = 10,
                passes             = 3,
                vibrancy           = 0.25,
                vibrancy_darkness  = 0.0,
                noise              = 0.02,
                contrast           = 1.0,
                brightness         = 1.0,
            },
            -- Only seen without the plugin, which draws the real two-layer shadow;
            -- range 16 (down from 40) is as tight as the soft drop-shadow look allows.
            shadow           = {
                enabled        = true,
                range          = 16,
                render_power   = 3,
                offset         = "0 4",
                color          = "rgba(0000002a)",
                color_inactive = "rgba(0000001a)",
            },
        },
    },

    -- Exact Windows 11 curves (decelerate cubic-bezier(0,0,0,1), accelerate (1,0,1,1)), zero overshoot.
    curves = {
        { name = "winFluentDecel", spec = { type = "bezier", points = { { 0.0, 0.0 }, { 0.0, 1.0 } } } },
        { name = "winFluentAccel", spec = { type = "bezier", points = { { 1.0, 0.0 }, { 1.0, 1.0 } } } },
    },

    -- Exact Windows 11 durations (in 250 ms = 2.5 ds, out 167 ms = 1.67 ds);
    -- Opening measured on recordings, docs/MOTION.md: from 0.83 of the size, seen after 83 ms.
    -- compositor layer animations disabled so shell animations never move twice.
    animations = {
        { leaf = "windowsIn",        enabled = true,  speed = 2.5,  bezier = "winFluentDecel", style = "popin 83%" },
        { leaf = "windowsOut",       enabled = true,  speed = 1.67, bezier = "winFluentAccel", style = "popin 90%" },
        { leaf = "windowsMove",      enabled = true,  speed = 2.5,  bezier = "winFluentDecel" },
        { leaf = "fadeIn",           enabled = true,  speed = 0.83, bezier = "default" },
        { leaf = "fadeOut",          enabled = true,  speed = 1.67, bezier = "winFluentAccel" },
        { leaf = "fade",             enabled = true,  speed = 2.5,  bezier = "winFluentDecel" },
        { leaf = "fadeDim",          enabled = true,  speed = 1.67, bezier = "winFluentDecel" },
        { leaf = "border",           enabled = true,  speed = 1.67, bezier = "winFluentDecel" },
        { leaf = "workspaces",       enabled = true,  speed = 2.5,  bezier = "winFluentDecel", style = "slide" },
        { leaf = "specialWorkspace", enabled = true,  speed = 2.5,  bezier = "winFluentDecel", style = "slidefadevert 18%" },
        { leaf = "layersIn",         enabled = false, speed = 1,    bezier = "winFluentDecel" },
        { leaf = "layersOut",        enabled = false, speed = 1,    bezier = "winFluentAccel" },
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
        -- Shell surfaces animate themselves in QML; prevent Hyprland layer double-animation.
        {
            name    = "muda-profile-windows-no-anim",
            match   = { namespace = MUDA_LAYER_NAMESPACE },
            no_anim = true,
        },
    },

    apply = function(ctx)
        -- The window in use lies on top, however it was chosen
        ctx.on("window.active", function(win, reason)
            local hovered = reason == 1 -- FOCUS_REASON_FFM, https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/desktop/state/FocusState.hpp
            if not win or not win.floating or hovered then
                return
            end
            pcall(hl.dispatch, hl.dsp.window.alter_zorder({ mode = "top", window = win }))
            if (tonumber(win.fullscreen) or 0) == 0 then
                return
            end
            -- Hyprland draws loose windows over a maximised one even when it lies on top, and the clicks then go to
            -- the one below the picture: lay them behind it. Small windows of the same program are its dialogs.
            local all = hl.get_windows() or {}
            for i = #all, 1, -1 do
                local other = all[i]
                if other.address ~= win.address and other.floating and not other.pinned and other.workspace and win.workspace
                    and other.workspace.id == win.workspace.id then
                    local dialog = other.pid == win.pid and other.size.x * other.size.y * 2 < win.size.x * win.size.y
                    pcall(hl.dispatch, hl.dsp.window.alter_zorder({ mode = dialog and "top" or "bottom", window = other }))
                end
            end
        end)
        ctx.state.bar_blur_rules = {
            on = ctx.add_layer_rule({
                name         = "muda-profile-windows-bar-blur",
                match        = { namespace = MUDA_BAR_NAMESPACE },
                blur         = true,
                blur_popups  = true,
                xray         = false,
                ignore_alpha = 0.5,
            }, "bar-blur"),
            -- Without the popups: their soft shadow would be blurred too. They are opaque
            low = ctx.add_layer_rule({
                name         = "muda-profile-windows-bar-blur-low",
                match        = { namespace = MUDA_BAR_NAMESPACE },
                blur         = true,
                blur_popups  = false,
                xray         = false,
                ignore_alpha = 0.02,
            }, "bar-blur-low"),
        }
        _G._muda_bar_blur_apply = function()
            if not ctx.state.gone then
                sync_bar_blur(ctx, decoration.is_reduced_effects(ctx.look))
            end
        end
        ctx.state.widgets_blur_rule = ctx.add_layer_rule({
            name         = "muda-profile-windows-widgets-blur",
            match        = { namespace = MUDA_WIDGETS_NAMESPACE },
            blur         = true,
            blur_popups  = true,
            xray         = true,
            ignore_alpha = 0.5,
        }, "widgets-blur")
        ctx.state.flyout_blur_rule = ctx.add_layer_rule({
            name         = "muda-profile-windows-flyout-blur",
            match        = { namespace = MUDA_FLYOUT_NAMESPACE },
            blur         = true,
            blur_popups  = true,
            xray         = false,
            ignore_alpha = 0.5,
        }, "flyout-blur")

        ctx.state.card_blur_rules = {}
        for _, spec in ipairs(MUDA_CARD_SPECS) do
            local key = "card-" .. spec.slot
            local handle = ctx.add_layer_rule({
                name         = "muda-profile-windows-" .. key,
                match        = { namespace = "^muda-(proto-)?" .. spec.slot .. (spec.ending or "-windows") .. "$" },
                blur         = true,
                blur_popups  = true,
                xray         = spec.xray,
                ignore_alpha = 0.5,
            }, key)
            if handle and handle.set_enabled then
                pcall(handle.set_enabled, handle, false)
            end
            ctx.state.card_blur_rules[#ctx.state.card_blur_rules + 1] = handle
        end
        ctx.state.unsub_deco = decoration.on_change(function()
            if not ctx.state.gone then
                paint(ctx)
            end
        end)

        displays.hold_unless_chosen(false)
        floating.enable(ctx)
        snap.enable(ctx, { gap = 4, titlebar_height = TITLEBAR_HEIGHT })

        if ctx.replace_bind then
            local keys = require("hyprland.windows_keys")
            ctx.drop_binds(keys.tiling_keys_unknown_to_windows())
            for _, key in ipairs(keys.windows(snap, floating)) do
                ctx.replace_bind(key[1], key[2], key[3], key[4])
            end
        end

        if paint(ctx) then
            local hb = hl.plugin.hyprbars
            ctx.state.hyprbars_applied = true

            -- hyprbars clears its button list only on config reload (which creates a
            -- fresh Lua state); register the three buttons once per hyprbars API table
            -- so repeated profile switches never duplicate buttons.
            if type(hb.add_button) == "function" and _G._muda_hyprbars_buttons_for ~= hb then
                -- From right to left. The plugin draws the glyph of each name and puts the
                -- window's address in place of %w; colours and size only have to parse.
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
                    name                = "muda-profile-windows-own-frame-" .. i,
                    match               = match,
                    ["hyprbars:no_bar"] = true,
                }, "own-frame-" .. i)
            end

            -- The style's own names and icons of apps (Notepad, Terminal), from the optional apps module
            local ok_apps, apps = pcall(function()
                return dofile(MODULES .. "/apps/identity.lua").load("windows", MODULES)
            end)
            icons.reset()
            local function identify(win, title_only)
                if not win then
                    return
                end
                local icon, title = nil, nil
                if ok_apps then
                    pcall(function()
                        if not title_only then
                            icon = apps.resolve(win.class).icon
                        end
                        title = apps.format_title(win.class, win.title)
                    end)
                end
                if not title_only then
                    pcall(hb.set_icon, win, icons.find(win.class, icon) or "")
                end
                pcall(hb.set_title, win, title ~= win.title and title or nil)
            end
            local function identify_all()
                for _, win in ipairs(hl.get_windows and hl.get_windows() or {}) do
                    identify(win, false)
                end
            end
            identify_all()
            -- At login, and after a change of style, the shell writes its list some seconds later
            if hl.timer then
                local size, left, timer = icons.size(), 60, nil
                timer = hl.timer(function()
                    left = left - 1
                    if ctx.state.gone or left <= 0 then
                        timer:set_enabled(false)
                    elseif icons.size() ~= size then
                        size = icons.size()
                        icons.reset()
                        identify_all()
                    end
                end, { timeout = 1000, type = "repeat" })
            end
            for _, event in ipairs({ "window.open", "window.class" }) do
                ctx.on(event, function(win) identify(win, false) end)
            end
            ctx.on("window.title", function(win) identify(win, true) end)
        end
        floating.settle()
    end,

    undo = function(ctx)
        ctx.state.gone = true
        if ctx.state.unsub_deco then
            ctx.state.unsub_deco()
            ctx.state.unsub_deco = nil
        end
        displays.hold_unless_chosen(true)
        floating.keep_places()
        snap.disable()
        floating.disable()
        if ctx.state.hyprbars_applied and ctx.has_plugin("hyprbars") then
            pcall(hl.config, { plugin = { hyprbars = { enabled = false } } })
            if knows_edges() then
                pcall(hl.config, { plugin = { hyprbars = { edges = false, move_cursor = "" } } })
            end
        end
    end,
}
