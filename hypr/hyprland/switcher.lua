-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Alt+Tab, the part that does not depend on a list being drawn. A tap shorter than LIST_MS changes the window here
-- and the shell is not asked at all; held longer, the list of the style opens and says which window it is.
-- New: looked at Hyprland's focus({ last = true }), which knows one step only, and cycle_next, which goes by place.

local files    = require("utils.files")
local windows  = require("utils.windows")
local minimize = require("hyprland.minimize")

local LIST_MS   = 120
local EXCLUSIVE = 1

local M = {}
local steps
local listed = false

local function tell(topic)
    hl.dispatch(hl.dsp.event("muda-shell>>event>>altTab." .. topic))
end

local function only_this_desktop()
    return files.read(files.lasting("multitasking.json")).altTabWindows == "current"
end

local function layer_holds_keyboard()
    for _, layer in ipairs(hl.get_layers()) do
        if layer.mapped and layer.keyboard_interactivity == EXCLUSIVE then return true end
    end
    return false
end

local function step_in_list(by)
    listed = true
    tell(by > 0 and "next" or "prev")
end

local function open_list()
    for _, by in ipairs(steps) do step_in_list(by) end
    steps = nil
end

function M.step(by)
    if steps then
        steps[#steps + 1] = by
    elseif listed or layer_holds_keyboard() then
        step_in_list(by)
    else
        local these = { by }
        steps = these
        hl.timer(function()
            if steps == these then open_list() end
        end, { timeout = LIST_MS, type = "oneshot" })
    end
end

function M.escape()
    if listed then
        listed = false
        tell("cancel")
    elseif steps then
        steps = nil
    else
        hl.dispatch(hl.dsp.window.cycle_next())
    end
end

function M.release()
    listed = false
    if not steps then
        tell("commit")
        return
    end
    local sum = 0
    for _, by in ipairs(steps) do sum = sum + by end
    steps = nil
    local here = only_this_desktop()
    local list = windows.last_used_first(function(win) return not here or windows.is_in_sight(win) end)
    if #list > 0 then minimize.show(list[sum % #list + 1]) end
end

return M
