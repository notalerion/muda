-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Swipes with 3 and 4 fingers, and what hot corners do. Three hands choose, the later one wins: the authors of the
-- desktop (SHIPPED), the profile file of the style (tokens.swipes, sent by shell/profiles/services/touch.qml), the
-- person (Settings: up and down in STATE/muda/touch.json, sideways in input.json, see input_kept.lua).
-- What holds in the end goes back to the shell, so that Settings shows it.
-- New: hl.gesture tells a Lua function how far the fingers are; end4 and hyprland-plugins use none for a panel.
local json = require("utils.json")
local vars = require("variables")
local M = {}

-- "side" is left and right in one
local SHIPPED = {
    [vars.workspaceSwipeFingers .. "side"] = "desktops",
    [vars.gestureFingers .. "up"] = "special",
    [vars.gestureFingers .. "down"] = "specialws",
    [vars.gestureFingersMore .. "down"] = "sleep",
}

-- Ways of the fingers, in the unit of the touchpad (Hyprland's own swipe between desktops takes 700)
local WHOLE = 300      -- Task View is open
local ENOUGH = 0.35    -- of it: let go here and it opens
local FLICK = 5        -- or this fast, on average for each report,
local FLICK_WAY = 40   -- and no touch by accident
local PRESS = 100      -- the desktop is shown
local FIRST, NEXT = 80, 150 -- one program further

local root = debug.getinfo(1, "S").source:match("^@(.+)/hypr/hyprland/[^/]+$")

local function read(path)
    local file = io.open(path)
    if not file then return {} end
    local ok, data = pcall(json.decode, file:read("a"))
    file:close()
    return ok and type(data) == "table" and data or {}
end

local function shell(text) hl.dispatch(hl.dsp.event("muda-shell>>" .. text)) end

local extra = require("utils.functions").toggle("specialws")
local own = {
    none = function() end,
    special = extra, -- in a corner; a swipe has it under the fingers
    specialws = extra,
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

local function task_view_open()
    for _, layer in ipairs(hl.get_layers()) do
        if layer.mapped and layer.namespace:find("taskView", 1, true) then return true end
    end
    return false
end

-- Fingers in the direction of the swipe
local function along(direction, delta)
    if direction == "up" then return -delta.y end
    if direction == "down" then return delta.y end
    return delta.x
end

-- A panel under the fingers: shell/profiles/Follow.qml
local function follow(slot, direction)
    local way, reports, told = 0, 0, 0
    local function tell(what) shell("follow>>" .. slot .. ">>" .. what) end
    return {
        start = function()
            way, reports, told = 0, 0, 0
            tell("start")
        end,
        update = function(e)
            way, reports = way + along(direction, e.delta), reports + 1
            local percent = math.floor(math.max(0, math.min(1, way / WHOLE)) * 100)
            if percent ~= told then
                told = percent
                tell(percent)
            end
        end,
        finish = function(e)
            local go = way > WHOLE * ENOUGH or way > FLICK_WAY and way / reports > FLICK
            tell(go and not e.cancelled and "go" or "back")
        end,
    }
end

-- As soon as the fingers are far enough, not when they leave. Over Task View it closes that first
local function desktop(direction)
    local closing, way, done = follow("taskView", direction), 0, false
    local over = false
    return {
        start = function(e)
            way, done, over = 0, false, task_view_open()
            if over then closing.start(e) end
        end,
        update = function(e)
            if over then return closing.update(e) end
            way = way + along(direction, e.delta)
            if not done and way >= PRESS then
                done = true
                own.desktop()
            end
        end,
        finish = function(e)
            if over then closing.finish(e) end
        end,
    }
end

-- Alt+Tab with the fingers: a short swipe goes to the last program, a longer one walks through the list
local function programs()
    local switcher = require("hyprland.switcher")
    local way, at, moved = 0, 0, false
    return {
        start = function() way, at, moved = 0, 0, false end,
        update = function(e)
            way = way + e.delta.x
            local far = math.abs(way)
            local want = far < FIRST and 0 or 1 + math.floor((far - FIRST) / NEXT)
            if way < 0 then want = -want end
            while at ~= want do
                local by = want > at and 1 or -1
                at, moved = at + by, true
                switcher.step(by)
            end
        end,
        finish = function(e)
            if not moved then return end
            if e.cancelled then switcher.escape() else switcher.release() end
        end,
    }
end

local function action(id, direction)
    if id == "desktops" then return "workspace" end
    if id == "special" then return "special" end
    if id == "programs" then return programs() end
    if id == "taskview" then return follow("taskView", direction) end
    if id == "desktop" then return desktop(direction) end
    return function() M.run(id) end
end

-- Which swipes there are now. A reload of the configuration makes a new Lua state and takes them all away; removing
-- one that is not there is an error on the screen
local set, style, sides = {}, {}, {}

local function wanted()
    local dir = os.getenv("XDG_STATE_HOME") or ((os.getenv("HOME") or "") .. "/.local/state")
    local out = {}
    for name in pairs(set) do out[name] = "none" end -- of the style before
    for _, from in ipairs({ SHIPPED, style, read(dir .. "/muda/touch.json").swipes or {}, sides }) do
        for name, id in pairs(from) do
            if tostring(name):match("^[3-5]%a+$") and type(id) == "string" then
                out[name] = id == "nothing" and "none" or id
            end
        end
    end
    return out
end

function M.apply()
    local told = {}
    for name, id in pairs(wanted()) do
        local fingers, direction = tonumber(name:sub(1, 1)), name:sub(2)
        if direction == "side" then direction = "horizontal" end
        if direction == "horizontal" or direction == "up" or direction == "down" then
            told[#told + 1] = name .. "=" .. id
            if (set[name] or "none") ~= id then
                if set[name] then pcall(hl.gesture, { fingers = fingers, direction = direction, action = "unset" }) end
                set[name] = nil
                if id ~= "none" and pcall(function()
                    hl.gesture({
                        fingers = fingers,
                        direction = direction,
                        action = action(id, direction),
                        workspace_name = id == "special" and "special" or nil,
                    })
                end) then
                    set[name] = id
                end
            end
        end
    end
    local text = table.concat(told, ",")
    pcall(shell, "swipes>>" .. text)
    return text
end

--- { ["3up"] = id, ... } of the profile file; empty: as the authors have it
function M.style(swipes)
    style = swipes
    return M.apply()
end

--- { ["3side"], ["4side"] } as the person chose them, nil where nothing was chosen
function M.sideways(swipes)
    sides = swipes
    M.apply()
end

return M
