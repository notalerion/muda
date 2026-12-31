-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Title bars of a style, drawn by the optional plugin hyprbars (plugins/hyprbars). A profile gives
-- values in `frame` (hypr/profiles/windows.lua, nothing.lua); without the plugin there are no bars.
-- From: hypr/profiles/windows.lua and nothing.lua, which each had their own.

local icons = require("hyprland.icons")

local M = {}

local MODULES = os.getenv("MUDA_MODULES_ROOT")
    or (debug.getinfo(1, "S").source:match("^@(.+)/hyprland/[^/]+$") or ".") .. "/../modules"

local NO_SHADOW = "rgba(00000000)"

local ACTION = {
    close    = [[hyprctl eval 'hl.dispatch(hl.dsp.window.close({ window = "address:%w" }))']],
    maximize = [[hyprctl eval 'hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", window = "address:%w" }))']],
    minimize = [[hyprctl eval 'require("hyprland.minimize").minimize("%w")']],
    menu     = [[hyprctl eval 'require("hyprland.window_menu").open("%w")']],
}
local RIGHT_TO_LEFT = { "close", "maximize", "minimize" }

local OWN_FRAME_WITHOUT_TELLING = {
    { class = "^org\\.quickshell$" },
    { class = "^muda-task-manager$" },
    { class = "^(steam|Spotify|spotify|discord|vesktop|equibop|code|Code|chromium|Chromium|google-chrome|Google-chrome|brave-browser|Brave-browser|vivaldi-stable|Vivaldi-stable|firefox)$", xwayland = true },
}

local shown
local buttons_until_reload = false

local function plugin(ctx)
    local bars = ctx.has_plugin("hyprbars") and hl.plugin and hl.plugin.hyprbars
    if not bars then
        return nil
    end
    local known, width = pcall(hl.get_config, "plugin.hyprbars.button_width")
    local has_our_patch = known and width ~= nil
    return has_our_patch and bars or nil
end

--- Colours of the bars. False when there are none
function M.paint(ctx, frame, colour, shadow)
    if not plugin(ctx) then
        return false
    end
    local config = {
        enabled                    = true,
        fluent                     = true,
        bar_color                  = colour.bar,
        bar_color_inactive         = colour.bar_inactive,
        col                        = {
            text            = colour.text,
            text_inactive   = colour.text_inactive,
            button_hover    = colour.hover,
            close_hover     = frame.close_hover,
            shadow          = shadow and colour.shadow or NO_SHADOW,
            shadow_inactive = shadow and colour.shadow_inactive or NO_SHADOW,
        },
        bar_title_enabled          = true,
        bar_buttons_alignment      = "right",
        bar_part_of_window         = true,
        bar_precedence_over_border = true,
        on_double_click            = ACTION.maximize,
        on_right_click             = frame.menu and ACTION.menu or "",
    }
    for key, value in pairs(frame.bar) do
        config[key] = value
    end
    ctx.set_config({ plugin = { hyprbars = config } })
    return true
end

local function program_name(programs, win)
    local name = programs and programs.resolve(win.class).name or ""
    if name == "" then
        local last_of_class = (win.class or ""):match("([^.]+)$")
        name = last_of_class or win.title or ""
    end
    return name:upper()
end

local function title_in_style(programs, win)
    local title = programs and programs.format_title(win.class, win.title)
    return title ~= win.title and title or nil
end

local function write_title(win)
    local text = shown.frame.names_only and program_name or title_in_style
    shown.bars.set_title(win, text(shown.programs, win))
end

local function draw_icon(win)
    if shown.frame.names_only then
        return
    end
    local icon = shown.programs and shown.programs.resolve(win.class).icon
    shown.bars.set_icon(win, icons.find(win.class, icon) or "")
end

local function identify(win)
    if win then
        write_title(win)
        draw_icon(win)
    end
end

--- The shell wrote the list of icons again
function M.renew()
    icons.reset()
    for _, win in ipairs(shown and hl.get_windows() or {}) do
        draw_icon(win)
    end
end

function M.start(ctx, frame)
    local bars = plugin(ctx)
    if not bars then
        return
    end
    if not buttons_until_reload then
        for _, name in ipairs(RIGHT_TO_LEFT) do
            bars.add_button({ bg_color = "rgba(00000000)", fg_color = "rgb(ffffff)", size = 10, icon = name, action = ACTION[name] })
        end
        buttons_until_reload = true
    end

    local own = { table.unpack(OWN_FRAME_WITHOUT_TELLING) }
    for _, match in ipairs(frame.own_frame or {}) do
        own[#own + 1] = match
    end
    for i, match in ipairs(own) do
        ctx.add_window_rule({
            name                = "muda-profile-" .. frame.style .. "-own-frame-" .. i,
            match               = match,
            ["hyprbars:no_bar"] = true,
        }, "own-frame-" .. i)
    end

    local found, programs = pcall(function()
        return dofile(MODULES .. "/apps/identity.lua").load(frame.style, MODULES)
    end)
    shown = { bars = bars, frame = frame, programs = found and programs or nil }
    icons.reset()
    for _, win in ipairs(hl.get_windows() or {}) do
        identify(win)
    end
    ctx.on("window.open", identify)
    ctx.on("window.class", identify)
    if not frame.names_only then
        ctx.on("window.title", function(win)
            if win then
                write_title(win)
            end
        end)
    end
end

function M.stop()
    for _, win in ipairs(shown and hl.get_windows() or {}) do
        shown.bars.set_title(win, nil)
    end
    shown = nil
end

return M
