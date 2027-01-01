-- SPDX-License-Identifier: GPL-3.0-or-later
-- Colours for eyes that confuse them: the whole screen through one matrix (colour_filters.json), chosen in Settings
-- (shell/services/ColourFilter.qml) and read here when Hyprland loads, so it is there before the shell and on the lock.
-- New: looked at the effect of KWin (its numbers are taken) and hyprshade, which has no strength and is one more program.

local files = require("utils.files")

local M = {}

local NUMBERS  = debug.getinfo(1, "S").source:match("^@(.+)/[^/]+$") .. "/colour_filters.json"
local STANDARD = "grey"

local SHADER = [[
#version 300 es
precision highp float;

in vec2 v_texcoord;
uniform sampler2D tex;
layout(location = 0) out vec4 fragColor;

const bool LIGHT = %s;
const vec3 RED = vec3(%s) / 10000.0;
const vec3 GREEN = vec3(%s) / 10000.0;
const vec3 BLUE = vec3(%s) / 10000.0;
const float ADD = float(%d);
const float STRENGTH = float(%d) / 100.0;

vec3 toLight(vec3 c) {
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 fromLight(vec3 c) {
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

void main() {
    vec4 seen = texture(tex, v_texcoord);
    vec3 c = LIGHT ? toLight(seen.rgb) : seen.rgb;
    vec3 turned = vec3(dot(RED, c), dot(GREEN, c), dot(BLUE, c)) + ADD;
    c = clamp(mix(c, turned, STRENGTH), 0.0, 1.0);
    fragColor = vec4(LIGHT ? fromLight(c) : c, seen.a);
}
]]

local function in_ten_thousandths(numbers)
    local out = {}
    for i, number in ipairs(numbers) do
        out[i] = string.format("%d", math.floor(number * 10000 + 0.5))
    end
    return table.concat(out, ", ")
end

local function filter_named(id)
    for _, filter in ipairs(files.read(NUMBERS).filters or {}) do
        if filter.id == id then
            return filter
        end
    end
end

local function whole_percent(strength)
    return math.floor(math.max(0, math.min(100, tonumber(strength) or 100)) + 0.5)
end

local function shader_of(filter, strength)
    local red, green, blue = table.unpack(filter.matrix)
    return SHADER:format(tostring(filter.light), in_ten_thousandths(red), in_ten_thousandths(green), in_ten_thousandths(blue), math.floor(filter.add), filter.strong and strength or 100)
end

-- Direct scanout goes past the shader: https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/output/Monitor.cpp#L1901
local scanout_before = nil
local function hold_scanout(held)
    if held and not scanout_before then
        scanout_before = tonumber((hl.get_config("render.direct_scanout"))) or 1
        hl.config({ render = { direct_scanout = 0 } })
    elseif not held and scanout_before then
        hl.config({ render = { direct_scanout = scanout_before } })
        scanout_before = nil
    end
end

function M.set(on, id, strength)
    local filter = on and filter_named(id or STANDARD)
    if not filter then
        if scanout_before then
            hl.config({ decoration = { screen_shader = "" } })
        end
        hold_scanout(false)
        return
    end
    local percent = whole_percent(strength)
    local path = files.session(string.format("muda-colours-%s-%d.frag", filter.id, percent))
    if files.put(path, shader_of(filter, percent)) then
        hl.config({ decoration = { screen_shader = path } })
        hold_scanout(true)
    end
end

function M.start()
    local kept = files.read(files.lasting("colour-filter.json"))
    if kept.on == true then
        M.set(true, kept.kind, kept.strength)
    end
end

return M
