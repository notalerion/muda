-- SPDX-License-Identifier: GPL-3.0-or-later
-- The keys of STATE/caelestia/displays.json, as shell/profiles/services/displays.js writes them:
-- desc:TEXT, with #SUM of the EDID when it has no serial, and @CONNECTOR when the same screen is there twice.
-- From: hyprland.lua and hyprland/displays.lua, which took them apart three times.

local files = require("utils.files")

local M = {}

local function round(n)
    return math.floor(n + 0.5)
end

function M.is_panel(name)
    return name:match("^eDP") or name:match("^LVDS") or name:match("^DSI")
end

function M.parts(key)
    local text, connector = tostring(key):match("^(desc:.*)@([%w-]+)$")
    text = text or tostring(key)
    local bare, sum = text:match("^(.*)#(%x+)$")
    return { screen = bare or text, sum = sum, connector = connector }
end

function M.without_sum(key)
    local parts = M.parts(key)
    return parts.screen .. (parts.connector and "@" .. parts.connector or "")
end

local function whole(s)
    if type(s) ~= "table" then return false end
    for _, name in ipairs({ "width", "height", "rate", "x", "y" }) do
        if not tonumber(s[name]) then return false end
    end
    return true
end

local VRR = { off = 0, always = 1, games = 2 }

--- Every field is named: hl.monitor keeps what the rule before had,
--- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/lua/bindings/LuaBindingsConfigRules.cpp#L1098
function M.colour(chosen)
    local c      = type(chosen) == "table" and chosen or {}
    local vrr    = VRR[c.vrr] or -1
    local icc    = type(c.icc) == "string" and files.exists(c.icc) and c.icc or nil
    local always = c.hdr == "always" and not icc
    return {
        vrr           = vrr,
        -- Hyprland does not see that a rule differs only in vrr, but sees this; any value below 0 means "as the screen says":
        -- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/shared/monitor/MonitorRule.cpp#L7
        min_luminance = -2 - vrr,
        bitdepth      = always and 10 or 8,
        cm            = always and "hdr" or "srgb",
        supports_hdr  = c.hdr == "off" and -1 or 0,
        sdrbrightness = always and tonumber(c.sdr) or 1,
        icc           = icc,
    }
end

function M.kept_rules(kept, colours)
    local with_sum, rules = {}, {}
    if type(kept) ~= "table" then return rules end
    for key in pairs(kept) do
        local parts = M.parts(key)
        if parts.sum and not parts.connector then with_sum[parts.screen] = (with_sum[parts.screen] or 0) + 1 end
    end
    for key, s in pairs(kept) do
        local parts = M.parts(key)
        local alone = not parts.connector and (parts.sum ~= nil) == (with_sum[parts.screen] == 1)
        if alone and whole(s) then
            rules[#rules + 1] = {
                output    = parts.screen,
                mode      = string.format("%dx%d@%.3f", round(s.width), round(s.height), s.rate),
                position  = string.format("%dx%d", round(s.x), round(s.y)),
                scale     = tonumber(s.scale) or 1,
                transform = tonumber(s.transform) or 0,
            }
            local colour = type(colours) == "table" and (colours[key] or colours[parts.screen])
            for name, value in pairs(colour and M.colour(colour) or {}) do rules[#rules][name] = value end
        end
    end
    return rules
end

return M
