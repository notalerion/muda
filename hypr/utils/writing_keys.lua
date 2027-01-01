-- SPDX-License-Identifier: GPL-3.0-or-later
-- Which keys write, which ask for something and which make a shortcut, by their place on the keyboard (xkb codes).
-- From: hypr/hyprland/hide_pointer.lua; the special keys: /usr/share/X11/xkb/symbols/inet

local WRITING  = { { 10, 22 }, { 24, 36 }, { 38, 49 }, { 51, 61 }, { 63, 63 }, { 65, 65 }, { 79, 91 }, { 94, 94 }, { 97, 97 }, { 104, 104 }, { 106, 106 }, { 132, 132 } }
local ENTER    = { { 36, 36 }, { 104, 104 } }
local ESC_TAB  = { { 9, 9 }, { 23, 23 } }
local F_KEYS   = { { 67, 76 }, { 95, 96 }, { 191, 197 }, { 202, 202 } }
local MENU     = { { 135, 135 }, { 147, 147 } }
local PRINT    = { { 107, 107 }, { 218, 218 } }
local PROGRAMS = { { 128, 128 }, { 142, 142 }, { 144, 144 }, { 146, 146 }, { 148, 148 }, { 152, 152 }, { 156, 159 }, { 162, 165 }, { 177, 177 }, { 179, 180 }, { 210, 212 }, { 220, 220 }, { 223, 229 }, { 234, 235 }, { 243, 243 } }

local function set_of(...)
    local set = {}
    for _, spans in ipairs({ ... }) do
        for _, span in ipairs(spans) do
            for code = span[1], span[2] do set[code] = true end
        end
    end
    return set
end

return {
    WRITES           = set_of(WRITING),
    ASKS             = set_of(ENTER, ESC_TAB, F_KEYS, MENU, PRINT, PROGRAMS),
    MAKES_A_SHORTCUT = { [37] = true, [105] = true, [64] = true, [133] = true, [134] = true },
}
