local function deep_copy(val, seen)
    if type(val) ~= "table" then
        return val
    end
    seen = seen or {}
    if seen[val] then
        return seen[val]
    end
    local out = {}
    seen[val] = out
    for k, v in pairs(val) do
        out[deep_copy(k, seen)] = deep_copy(v, seen)
    end
    return out
end

local default_curves = {
    { name = "specialWorkSwitch", spec = { type = "bezier", points = { { 0.05, 0.7 }, { 0.1, 1 } } } },
    { name = "emphasizedAccel",   spec = { type = "bezier", points = { { 0.3, 0 }, { 0.8, 0.15 } } } },
    { name = "emphasizedDecel",   spec = { type = "bezier", points = { { 0.05, 0.7 }, { 0.1, 1 } } } },
    { name = "standard",          spec = { type = "bezier", points = { { 0.2, 0 }, { 0, 1 } } } },
}

local default_animations = {
    -- Shell surfaces (Start, flyouts, bars, overlays) animate themselves on the GPU;
    -- keep compositor layer animations off so nothing moves or fades twice.
    { leaf = "layersIn",         enabled = false, speed = 2, bezier = "emphasizedDecel" },
    { leaf = "layersOut",        enabled = false, speed = 2, bezier = "emphasizedAccel" },
    { leaf = "fadeLayers",       enabled = false, speed = 2, bezier = "standard" },

    { leaf = "windowsIn",        enabled = true, speed = 5, bezier = "emphasizedDecel" },
    { leaf = "windowsOut",       enabled = true, speed = 3, bezier = "emphasizedAccel" },
    { leaf = "windowsMove",      enabled = true, speed = 6, bezier = "standard" },
    { leaf = "workspaces",       enabled = true, speed = 5, bezier = "standard" },

    { leaf = "specialWorkspace", enabled = true, speed = 4, bezier = "specialWorkSwitch", style = "slidefadevert 15%" },
    { leaf = "fade",             enabled = true, speed = 6, bezier = "standard" },
    { leaf = "fadeDim",          enabled = true, speed = 6, bezier = "standard" },
    { leaf = "border",           enabled = true, speed = 6, bezier = "standard" },
}

-- Base curves and animations (defaults plus any user overrides from hypr-user.lua)
-- recorded during config load so profile undo restores user overrides intact.
local recorded_curves = {}
local curve_order     = {}
local recorded_anims  = {}
local anim_order      = {}

local function record_curve(name, spec)
    if type(name) ~= "string" or type(spec) ~= "table" then
        return
    end
    if recorded_curves[name] == nil then
        curve_order[#curve_order + 1] = name
    end
    recorded_curves[name] = deep_copy(spec)
end

local function record_animation(spec)
    if type(spec) ~= "table" or type(spec.leaf) ~= "string" then
        return
    end
    if recorded_anims[spec.leaf] == nil then
        anim_order[#anim_order + 1] = spec.leaf
    end
    recorded_anims[spec.leaf] = deep_copy(spec)
end

local function apply_defaults()
    hl.config({
        animations = {
            enabled = true,
        },
    })

    for _, c in ipairs(default_curves) do
        record_curve(c.name, c.spec)
        hl.curve(c.name, c.spec)
    end

    for _, a in ipairs(default_animations) do
        record_animation(a)
        hl.animation(a)
    end
end

local function restore_base()
    for _, name in ipairs(curve_order) do
        hl.curve(name, deep_copy(recorded_curves[name]))
    end
    for _, leaf in ipairs(anim_order) do
        hl.animation(deep_copy(recorded_anims[leaf]))
    end
end

-- Read-only proxy around `hl` used while loading hypr-user.lua so user calls to
-- hl.curve / hl.animation are recorded without mutating Hyprland's read-only hl object.
local function wrap_hl(real_hl)
    local overrides = {
        curve = function(name, spec)
            local res = real_hl.curve(name, spec)
            record_curve(name, spec)
            return res
        end,
        animation = function(spec)
            local res = real_hl.animation(spec)
            record_animation(spec)
            return res
        end,
    }
    return setmetatable(overrides, {
        __index = real_hl,
        __newindex = function()
            error("attempt to modify read-only hl object", 2)
        end,
    })
end

apply_defaults()

return {
    apply_defaults   = apply_defaults,
    restore_base     = restore_base,
    record_curve     = record_curve,
    record_animation = record_animation,
    wrap_hl          = wrap_hl,
}
