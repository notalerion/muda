-- SPDX-License-Identifier: GPL-3.0-or-later
-- The keys of STATE/caelestia/displays.json, as shell/profiles/services/displays.js writes them:
-- desc:TEXT, with #SUM of the EDID when it has no serial, and @CONNECTOR when the same screen is there twice.
-- From: hyprland.lua and hyprland/displays.lua, which took them apart three times.

local M = {}

local function round(n)
    return math.floor(n + 0.5)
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

function M.kept_rules(kept)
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
        end
    end
    return rules
end

return M
