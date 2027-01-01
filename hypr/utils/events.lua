-- SPDX-License-Identifier: GPL-3.0-or-later
-- What the shell is told, and buttons of the mouse that are heard while the window gets them too.
-- New: looked at utils/windows.lua; find_pointer, handover, snap and typing each had these for themselves

local M = { CLICKS = { "mouse:272", "mouse:273", "mouse:274" }, WHEEL = { "mouse_down", "mouse_up" } }

function M.tell(topic, text)
    hl.dispatch(hl.dsp.event("muda-shell>>" .. topic .. (text and ">>" .. text or "")))
end

function M.overhear(buttons, act, about, at_release)
    local binds = {}
    for _, button in ipairs(buttons) do
        binds[#binds + 1] = hl.bind(button, act,
            { non_consuming = true, transparent = true, ignore_mods = true, release = at_release, description = "muda: " .. about })
    end
    return binds
end

return M
