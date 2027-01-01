-- SPDX-License-Identifier: GPL-3.0-or-later
-- Black for the others while the screen is shared: windows (Settings > Security, modules/security/security.py option sharing)
-- and our notifications (the choices of recording, shell/profiles/services/capture.qml).
-- New: looked at input_kept.lua and touch.lua; read here when Hyprland loads, so a reload never leaves a moment without them.
local classes = require("utils.class")
local files = require("utils.files")
local M = {}

local rules = {}
local cover = nil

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
            match           = { class = classes.exactly(class) },
            no_screen_share = true,
        })
    end
    for class, rule in pairs(rules) do
        rule:set_enabled(set[class] == true)
    end

    local covered = files.read(files.state("caelestia/record.json")).hideNotifications == true
    if covered and not cover then
        cover = hl.layer_rule({
            name            = "muda-cover-notifications",
            match           = { namespace = "^muda-((proto-)?notifications.*|fallback-notifs)$" },
            no_screen_share = true,
        })
    elseif cover then
        cover:set_enabled(covered)
    end
end

return M
