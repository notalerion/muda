-- SPDX-License-Identifier: GPL-3.0-or-later
-- The screens off by hand, until somebody is there again. The first key only wakes them: no window gets it.
-- New: looked at misc:key_press_enables_dpms of Hyprland, which wakes at the release of the key that asked, and types the first one into the window

local M = {}

local SUBMAP = "mudadark"

local before

function M.enter()
    before = before or {
        mouse_move_enables_dpms = hl.get_config("misc.mouse_move_enables_dpms"),
        key_press_enables_dpms  = hl.get_config("misc.key_press_enables_dpms"),
    }
    hl.config({ misc = { mouse_move_enables_dpms = false, key_press_enables_dpms = false } })
    if hl.get_current_submap() == "" then hl.dispatch(hl.dsp.submap(SUBMAP)) end
    hl.dispatch(hl.dsp.dpms({ action = "disable" }))
end

function M.leave()
    if hl.get_current_submap() == SUBMAP then hl.dispatch(hl.dsp.submap("reset")) end
    hl.dispatch(hl.dsp.dpms({ action = "enable" }))
    if before then hl.config({ misc = before }) end
    before = nil
end

local function woken_by_key()
    M.leave()
    hl.dispatch(hl.dsp.event("muda-shell>>event>>screens.woken"))
end

if hl.define_submap then
    hl.define_submap(SUBMAP, function()
        hl.bind("catchall", woken_by_key, { locked = true, ignore_mods = true, dont_inhibit = true })
    end)
end

return M
