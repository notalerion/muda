-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Swipes up and down with 3 and 4 fingers, and what hot corners do. Settings > Swipes & corners
-- (shell/profiles/services/touch.qml) keeps the choice in STATE/muda/touch.json. Left and right are
-- in input_kept.lua. Not chosen: as gestures.lua has it.
local json = require("utils.json")
local vars = require("variables")
local M = {}

local root = debug.getinfo(1, "S").source:match("^@(.+)/hypr/hyprland/[^/]+$")

local function read(path)
    local file = io.open(path)
    if not file then return {} end
    local ok, data = pcall(json.decode, file:read("a"))
    file:close()
    return ok and type(data) == "table" and data or {}
end

local function shell(text) hl.dispatch(hl.dsp.event("muda-shell>>" .. text)) end

local own = {
    none = function() end,
    taskview = function() shell("toggle>>taskView") end,
    quick = function() shell("toggle>>quickSettings") end,
    widgets = function() shell("toggle>>widgets") end,
    games = function() shell("event>>games.open") end,
    desktop = function()
        local floating = require("hyprland.floating")
        if floating.is_desktop_shown() then floating.restore_desktop() else floating.show_desktop() end
    end,
    maximise = function() require("hyprland.snap").toggle_maximize() end,
    minimise = function() require("hyprland.minimize").minimize() end,
    close = function() hl.dispatch(hl.dsp.window.close()) end,
}

--- id: one of those above, or of modules/device-keys/actions.json
function M.run(id)
    if own[id] then return own[id]() end
    for _, action in ipairs(read((root or "") .. "/modules/device-keys/actions.json").actions or {}) do
        if action.id == id then
            if action.event then return shell(action.event) end
            local keys = action.key or vars[action.variable]
            while type(keys) == "table" do keys = keys[1] end
            local does = require("hyprland.keymap").action(keys or "")
            if does then hl.dispatch(does) end
            return
        end
    end
end

-- Removing a swipe that is not there is an error on the screen. A reload of the configuration
-- makes a new Lua state, so this begins with those of gestures.lua
_G.MUDA_TOUCH = _G.MUDA_TOUCH or {
    [vars.gestureFingers .. "up"] = true,
    [vars.gestureFingers .. "down"] = true,
    [vars.gestureFingersMore .. "down"] = true,
}

function M.apply()
    local dir = os.getenv("XDG_STATE_HOME") or ((os.getenv("HOME") or "") .. "/.local/state")
    local set = _G.MUDA_TOUCH
    for name, id in pairs(read(dir .. "/muda/touch.json").swipes or {}) do
        local fingers, direction = tostring(name):match("^([34])(%a+)$")
        if (direction == "up" or direction == "down") and type(id) == "string" then
            fingers = tonumber(fingers)
            if set[name] then pcall(hl.gesture, { fingers = fingers, direction = direction, action = "unset" }) end
            set[name] = id ~= "none"
            if set[name] then
                pcall(hl.gesture, { fingers = fingers, direction = direction, action = function() M.run(id) end })
            end
        end
    end
end

return M
