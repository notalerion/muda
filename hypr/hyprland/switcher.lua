-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Alt+Tab, the part that does not depend on a list being drawn. A tap shorter than LIST_MS changes the window here
-- and the shell is not asked at all; held longer, the list of the style opens and says which window it is.
-- New: looked at Hyprland's focus({ last = true }), which knows one step only, and cycle_next, which goes by place.

local json     = require("utils.json")
local minimize = require("hyprland.minimize")

local LIST_MS   = 120
local EXCLUSIVE = 1

local M = {}
local steps, waiting
local listed = false

local function tell(topic)
    hl.dispatch(hl.dsp.event("muda-shell>>event>>altTab." .. topic))
end

local function only_this_desktop()
    local base = os.getenv("XDG_STATE_HOME")
    if not base or base == "" then base = (os.getenv("HOME") or "") .. "/.local/state" end
    local file = io.open(base .. "/muda/multitasking.json", "r")
    if not file then return false end
    local ok, read = pcall(json.decode, file:read("a"))
    file:close()
    return ok and type(read) == "table" and read.altTabWindows == "current"
end

local function on_shown_desktop(win)
    local ws = win.monitor and win.monitor.active_workspace
    return ws and win.workspace and win.workspace.id == ws.id
end

local function last_used_first()
    local here, out = only_this_desktop(), {}
    for _, win in ipairs(hl.get_windows() or {}) do
        if win.mapped ~= false and (not here or on_shown_desktop(win)) then out[#out + 1] = win end
    end
    table.sort(out, function(a, b) return (a.focus_history_id or 0) < (b.focus_history_id or 0) end)
    return out
end

local function go(win)
    if minimize.is_minimized(win) then
        minimize.restore(win)
        return
    end
    hl.dispatch(hl.dsp.focus({ window = win }))
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = win }))
end

local function layer_holds_keyboard()
    for _, layer in ipairs(hl.get_layers()) do
        if layer.mapped and layer.keyboard_interactivity == EXCLUSIVE then return true end
    end
    return false
end

local function stop_waiting()
    if waiting then waiting:set_enabled(false) end
    waiting = nil
end

local function step_in_list(by)
    listed = true
    tell(by > 0 and "next" or "prev")
end

local function open_list()
    stop_waiting()
    for _, by in ipairs(steps or {}) do step_in_list(by) end
    steps = nil
end

function M.step(by)
    if steps then
        steps[#steps + 1] = by
    elseif listed or layer_holds_keyboard() then
        step_in_list(by)
    else
        steps = { by }
        waiting = hl.timer(open_list, { timeout = LIST_MS, type = "oneshot" })
    end
end

function M.escape()
    if listed then
        listed = false
        tell("cancel")
    elseif steps then
        stop_waiting()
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
    stop_waiting()
    local sum = 0
    for _, by in ipairs(steps) do sum = sum + by end
    steps = nil
    local list = last_used_first()
    if #list > 0 then go(list[sum % #list + 1]) end
end

return M
