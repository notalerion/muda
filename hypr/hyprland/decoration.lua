local files = require("utils.files")
local vars  = require("variables")
local scheme = require("scheme.current")

local CONTRAST_BORDER = 3

-- Read ~/.config/caelestia/shell.json for the single reduced-effects / transparency switch
-- without ever writing to user files.
local function shell_reduced_effects()
    local app = files.read(files.config("caelestia/shell.json")).appearance
    if type(app) ~= "table" then
        return false
    end
    return app.reducedEffects == true or type(app.transparency) == "table" and app.transparency.blurEnabled == false
end

local contrast, framed = files.read(files.lasting("high-contrast.json")).on == true, false

local function is_contrast()
    return contrast
end

local function is_reduced_effects(look)
    if contrast then
        return true
    end
    if _G.MUDA_REDUCED_EFFECTS ~= nil then
        return _G.MUDA_REDUCED_EFFECTS == true
    end
    local env = os.getenv("MUDA_REDUCED_EFFECTS")
    if env == "1" or env == "true" then
        return true
    end
    if vars.reducedEffects == true then
        return true
    end
    if type(look) == "table" and look.reduced_effects == true then
        return true
    end
    return shell_reduced_effects()
end

local opaque_override_rule = nil

hl.config({
    debug  = { damage_tracking = 2, vfr = true },
    render = { direct_scanout = 1 },
})

local function sync_frame()
    if not contrast and not framed then
        return
    end
    framed = contrast
    hl.config({
        general = {
            border_size = contrast and CONTRAST_BORDER or vars.windowBorderSize,
            col = {
                active_border   = contrast and "rgb(" .. scheme.onSurface .. ")" or vars.activeWindowBorderColour,
                inactive_border = contrast and "rgb(" .. scheme.outline .. ")" or vars.inactiveWindowBorderColour,
            },
        },
    })
end

local function paint()
    sync_frame()
    local reduced = is_reduced_effects()
    -- Default shadowRange in variables.lua is 15 at render_power 4 (outer half < 1/255 alpha);
    -- clamp untouched default to 8 at render_power 3 while preserving explicit user overrides.
    local shadow_range = (vars.shadowRange == 15) and 8 or (vars.shadowRange or 8)
    local shadow_power = (vars.shadowRange == 15 and vars.shadowRenderPower == 4) and 3 or (vars.shadowRenderPower or 3)

    hl.config({
        decoration = {
            rounding         = vars.windowRounding,
            rounding_power   = vars.windowRoundingPower,
            active_opacity   = 1.0,
            inactive_opacity = 1.0,

            blur = {
                enabled           = (not reduced) and vars.blurEnabled,
                xray              = vars.blurXray,
                special           = vars.blurSpecialWs,
                ignore_opacity    = true,
                new_optimizations = true,
                popups            = (not reduced) and vars.blurPopups,
                input_methods     = (not reduced) and vars.blurInputMethods,
                size              = vars.blurSize,
                passes            = vars.blurPasses,
            },

            shadow = {
                enabled        = (not reduced) and vars.shadowEnabled,
                range          = shadow_range,
                render_power   = shadow_power,
                color          = vars.shadowColour,
                color_inactive = vars.shadowColour,
            },
        },
    })

    if opaque_override_rule then
        opaque_override_rule:set_enabled(reduced)
    elseif reduced then
        opaque_override_rule = hl.window_rule({
            name    = "muda-reduced-effects-opaque",
            match   = { fullscreen = false },
            opacity = "1.0 override",
        })
    end
end

local listener

local function on_change(fn)
    listener = fn
end

local function sync()
    paint()
    if listener then pcall(listener) end
end

local function set_reduced_effects(on)
    _G.MUDA_REDUCED_EFFECTS = on
    sync()
end

local function set_contrast(on)
    contrast = on == true
    sync()
end

-- A style keeps the values it finds and gives them back when it goes: that must not be the reduced ones
local function with_full_effects(change)
    local held, strong = _G.MUDA_REDUCED_EFFECTS, contrast
    if held == nil and not strong then return change() end
    contrast = false
    set_reduced_effects(nil)
    local out = table.pack(pcall(change))
    contrast = strong
    set_reduced_effects(held)
    if not out[1] then error(out[2], 0) end
    return table.unpack(out, 2, out.n)
end

paint()

return {
    with_full_effects   = with_full_effects,
    is_reduced_effects  = is_reduced_effects,
    set_reduced_effects = set_reduced_effects,
    is_contrast         = is_contrast,
    contrast_border     = CONTRAST_BORDER,
    set_contrast        = set_contrast,
    on_change           = on_change,
}
