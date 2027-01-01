-- SPDX-License-Identifier: GPL-3.0-or-later
-- One act after a while; a new start forgets the one before. New: looked at hl.timer, which does not say whether it still runs
-- Hyprland keeps a timer that is switched off until the next reload, so each countdown has one and winds it up again:
-- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/lua/bindings/LuaBindingsToplevel.cpp#L451

return function()
    local timer, waits
    local M = {}

    function M.runs() return waits ~= nil end

    function M.stop()
        if waits then timer:set_enabled(false) end
        waits = nil
    end

    local function ring()
        local act = waits
        timer, waits = nil, nil
        act()
    end

    function M.start(ms, act)
        waits = act
        if timer then
            timer:set_timeout(ms)
        else
            timer = hl.timer(ring, { timeout = ms, type = "oneshot" })
        end
    end

    function M.start_once(ms, act)
        if not waits then M.start(ms, act) end
    end

    --- Does at once what still waits
    function M.now()
        local act = waits
        if not act then return end
        M.stop()
        act()
    end

    return M
end
