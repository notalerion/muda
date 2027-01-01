-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- What a style draws around its windows and behind its panels, from the values `frame` and `glass`
-- of its profile: border, corners, shadow, title bar, blur. No style is named here.
-- From: hypr/profiles/windows.lua and nothing.lua, which each had their own.

local decoration = require("hyprland.decoration")
local titlebars  = require("hyprland.titlebars")

local M = {}

local SOFTNESS = { light = { 6, 2 }, normal = { 10, 3 }, strong = { 14, 4 } }
local CORNERS  = { round = 8, small = 4, square = 0 }

local FADE_STEP, FADE_MOST = 5, 40
local OWN_GLASS_OR_PICTURES = "negative:^(org\\.quickshell|muda-.*|kitty|mpv|vlc|imv|gimp.*|krita|org\\.kde\\.(gwenview|kdenlive)|com\\.obsproject\\.Studio|steam_app_.*)$"

local function channels(hex)
    local r, g, b = hex:match("^#(%x%x)(%x%x)(%x%x)$")
    return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
end

-- From: shell/pieces/Tint.js
local function grey_tinted(colour, accent, amount)
    local head, grey, alpha = colour:match("^(rgba?%()(%x%x)%x%x%x%x(%x*%))$")
    if not head or amount <= 0 then
        return colour
    end
    local r, g, b = channels(accent)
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

local function text_on(accent)
    local function linear(v)
        return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
    end
    local r, g, b = channels(accent)
    local light = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    return light > 0.179 and "rgb(000000)" or "rgb(ffffff)"
end

local HIGH_CONTRAST = {
    dark  = { bar = "rgb(000000)", text = "rgb(ffffff)", text_inactive = "rgb(a6a6a6)", hover = "rgb(767676)", border = "rgb(767676)", border_active = "rgb(ffffff)" },
    light = { bar = "rgb(ffffff)", text = "rgb(000000)", text_inactive = "rgb(595959)", hover = "rgb(a6a6a6)", border = "rgb(767676)", border_active = "rgb(000000)" },
}

local function palette(frame, look)
    local out = {}
    for name, colour in pairs(frame[look.mode]) do
        out[name] = colour
    end
    if decoration.is_contrast() then
        for name, colour in pairs(HIGH_CONTRAST[look.mode]) do
            out[name] = colour
        end
        out.bar_inactive = out.bar
        return out
    end
    if frame.follows_choices then
        for _, name in ipairs({ "bar", "border", "border_active" }) do
            out[name] = grey_tinted(out[name], look.accent, look.tint)
        end
    end
    out.bar_inactive = out.bar
    if frame.follows_choices and look.accent_frame then
        local fill = "rgb(" .. look.accent:sub(2) .. ")"
        out.bar, out.border_active, out.text = fill, fill, text_on(look.accent)
    end
    return out
end

local function chosen_shape(look, reduced)
    local soft = SOFTNESS[look.softness] or SOFTNESS.normal
    return {
        general    = { border_size = look.border == false and 0 or 1 },
        decoration = {
            rounding = CORNERS[look.corners] or CORNERS.round,
            blur     = { enabled = not reduced, popups = not reduced, size = soft[1], passes = soft[2] },
        },
    }
end

local function one_rule_for_each_fade(ctx, look, reduced)
    local chosen = not reduced and look.blur and tonumber(look.fade) or 0
    local want   = math.max(0, math.min(FADE_MOST, math.floor(chosen / FADE_STEP + 0.5) * FADE_STEP))
    local fades  = ctx.state.fades
    if want > 0 and not fades[want] then
        fades[want] = ctx.add_window_rule({
            name    = "muda-profile-fade-" .. want,
            match   = { fullscreen = false, class = OWN_GLASS_OR_PICTURES },
            opacity = string.format("%.2f override", 1 - want / 100),
        }, "fade-" .. want)
    end
    for step, rule in pairs(fades) do
        rule:set_enabled(step == want)
    end
end

-- _G._muda_bar_blur: "on", "low" or "off", written by shell/profiles/services/wm.qml
local function sync_glass(ctx)
    local reduced = decoration.is_reduced_effects(ctx.look)
    local bar     = _G._muda_bar_blur or "on"
    for _, glass in ipairs(ctx.state.glass) do
        glass.rule:set_enabled(not reduced and (glass.bar == nil or glass.bar == bar))
    end
end

function M.paint(ctx, frame)
    local look    = ctx.look
    local reduced = decoration.is_reduced_effects(look)
    local colour  = palette(frame, look)
    local shadow  = not reduced and not (frame.follows_choices and look.shadow == false)
    local barred  = titlebars.paint(ctx, frame, colour, shadow)
    ctx.set_config({
        general    = {
            hover_icon_on_border = not (barred and frame.bar.edges),
            col = { active_border = colour.border_active, inactive_border = colour.border },
        },
        decoration = {
            shadow = { enabled = shadow and not barred, color = colour.shadow, color_inactive = colour.shadow_inactive },
        },
    })
    if frame.follows_choices then
        ctx.set_config(chosen_shape(look, reduced))
        one_rule_for_each_fade(ctx, look, reduced)
    end
    if decoration.is_contrast() then
        ctx.set_config({ general = { border_size = decoration.contrast_border } })
    end
    sync_glass(ctx)
end

function M.start(ctx, frame, glass)
    ctx.state.fades = {}
    ctx.state.glass = {}
    for _, each in ipairs(glass or {}) do
        table.insert(ctx.state.glass, { bar = each.bar, rule = ctx.add_layer_rule(each.rule) })
    end
    _G._muda_bar_blur_apply = function() sync_glass(ctx) end
    M.paint(ctx, frame)
    titlebars.start(ctx, frame)
end

function M.stop()
    _G._muda_bar_blur_apply = nil
    titlebars.stop()
end

return M
