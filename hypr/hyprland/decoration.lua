local json = require("utils.json")
local vars = require("variables")

-- Read ~/.config/caelestia/shell.json for the single reduced-effects / transparency switch
-- without ever writing to user files.
local function shell_reduced_effects()
    local cfg_root = os.getenv("XDG_CONFIG_HOME")
    if not cfg_root or cfg_root == "" then
        local home = os.getenv("HOME") or ""
        if home == "" then
            return false
        end
        cfg_root = home .. "/.config"
    end
    local f = io.open(cfg_root .. "/caelestia/shell.json", "r")
    if not f then
        return false
    end
    local raw = f:read("*a")
    f:close()
    if not raw or raw == "" then
        return false
    end
    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= "table" then
        return false
    end
    local app = type(data.appearance) == "table" and data.appearance or nil
    if not app then
        return false
    end
    if app.reducedEffects == true then
        return true
    end
    if type(app.transparency) == "table" and app.transparency.blurEnabled == false then
        return true
    end
    return false
end

local function is_reduced_effects(look)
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

local function sync_base()
    local reduced = is_reduced_effects()
    -- Default shadowRange in variables.lua is 15 at render_power 4 (outer half < 1/255 alpha);
    -- clamp untouched default to 8 at render_power 3 while preserving explicit user overrides.
    local shadow_range = (vars.shadowRange == 15) and 8 or (vars.shadowRange or 8)
    local shadow_power = (vars.shadowRange == 15 and vars.shadowRenderPower == 4) and 3 or (vars.shadowRenderPower or 3)

    hl.config({
        debug = {
            damage_tracking = 2, -- full damage tracking
            vfr             = true,
        },

        render = {
            direct_scanout = 1, -- direct scanout for fullscreen windows
        },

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
                enabled      = (not reduced) and vars.shadowEnabled,
                range        = shadow_range,
                render_power = shadow_power,
                color        = vars.shadowColour,
            },
        },
    })

    if hl.window_rule then
        if reduced then
            if opaque_override_rule and opaque_override_rule.set_enabled then
                opaque_override_rule:set_enabled(true)
            else
                opaque_override_rule = hl.window_rule({
                    name    = "muda-reduced-effects-opaque",
                    match   = { fullscreen = false },
                    opacity = "1.0 override",
                })
            end
        elseif opaque_override_rule and opaque_override_rule.set_enabled then
            opaque_override_rule:set_enabled(false)
        end
    end
end

local listeners = {}

local function notify_listeners()
    for fn in pairs(listeners) do
        pcall(fn)
    end
end

local function on_change(fn)
    if type(fn) ~= "function" then
        return function() end
    end
    listeners[fn] = true
    return function()
        listeners[fn] = nil
    end
end

local function sync()
    sync_base()
    notify_listeners()
end

local function set_reduced_effects(on)
    if on == nil then
        _G.MUDA_REDUCED_EFFECTS = nil
    else
        _G.MUDA_REDUCED_EFFECTS = (on == true)
    end
    sync()
end

-- A style keeps the values it finds and gives them back when it goes: that must not be the reduced ones
local function with_full_effects(change)
    local held = _G.MUDA_REDUCED_EFFECTS
    if held == nil then return change() end
    set_reduced_effects(nil)
    local out = table.pack(pcall(change))
    set_reduced_effects(held)
    if not out[1] then error(out[2], 0) end
    return table.unpack(out, 2, out.n)
end

sync_base()

return {
    with_full_effects   = with_full_effects,
    is_reduced_effects  = is_reduced_effects,
    set_reduced_effects = set_reduced_effects,
    on_change           = on_change,
    sync                = sync,
    sync_base           = sync,
}
