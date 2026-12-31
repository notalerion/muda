-- SPDX-License-Identifier: GPL-3.0-or-later
-- Windows that are black for the others while the screen is shared (Settings > Security, modules/security/security.py option sharing).
-- New: looked at input_kept.lua and touch.lua; read here when Hyprland loads, so a reload never leaves a moment without them.
local files = require("utils.files")
local M = {}

local rules = {}

local function chosen()
    local sharing, set = files.read(files.config("muda/security.json")).sharing, {}
    for _, class in ipairs(type(sharing) == "table" and sharing or {}) do
        set[tostring(class)] = true
    end
    return set
end

function M.apply()
    local set = chosen()
    for class in pairs(set) do
        rules[class] = rules[class] or hl.window_rule({
            name            = "muda-hidden-" .. class,
            match           = { class = "^(" .. class:gsub("%.", "\\.") .. ")$" },
            no_screen_share = true,
        })
    end
    for class, rule in pairs(rules) do
        rule:set_enabled(set[class] == true)
    end
end

return M
