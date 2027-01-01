-- SPDX-License-Identifier: GPL-3.0-or-later
-- One act after a while; a new start forgets the one before. New: looked at hl.timer, which does not say whether it still runs

return function()
    local timer, waits
    local M = {}

    function M.runs() return timer ~= nil end

    function M.stop()
        if timer then timer:set_enabled(false) end
        timer = nil
    end

    function M.start(ms, act)
        M.stop()
        waits = act
        timer = hl.timer(function()
            timer = nil
            act()
        end, { timeout = ms, type = "oneshot" })
    end

    function M.start_once(ms, act)
        if not timer then M.start(ms, act) end
    end

    --- Does at once what still waits
    function M.now()
        if not timer then return end
        M.stop()
        waits()
    end

    return M
end
