-- SPDX-License-Identifier: GPL-3.0-or-later
-- What the kernel says of each keyboard, mouse, touchpad and glass; Hyprland gives their names only.
-- From: hyprland/touch_screen.lua, turned.lua and laptop_keys.lua, which each read it for themselves

local files = require("utils.files")

local M = { BLUETOOTH = "0005" }

-- https://github.com/torvalds/linux/blob/master/include/uapi/linux/input-event-codes.h
local KEY_Q, KEY_ENTER, KEY_SPACE = 16, 28, 57
local USB, YUBICO_POSING_AS_KEYBOARD = "0003", "1050"

function M.blocks()
    local out = {}
    for block in ((files.text("/proc/bus/input/devices") or "") .. "\n\n"):gmatch("(.-)\n\n") do out[#out + 1] = block end
    return out
end

function M.has(block, line, bit)
    local words = {}
    for word in (block:match("B: " .. line .. "=([%x ]+)") or ""):gmatch("%x+") do words[#words + 1] = word end
    local word  = words[#words - bit // 64] or ""
    local place = #word - bit % 64 // 4
    local digit = place > 0 and tonumber(word:sub(place, place), 16) or 0
    return digit >> bit % 4 & 1 == 1
end

function M.is_keyboard(block)
    return M.has(block, "KEY", KEY_Q) and M.has(block, "KEY", KEY_ENTER) and M.has(block, "KEY", KEY_SPACE)
end

function M.in_reach(block, folded)
    local bus, vendor = block:match("I: Bus=(%x+) Vendor=(%x+)")
    return not block:find("Sysfs=/devices/virtual/input/", 1, true) and vendor ~= YUBICO_POSING_AS_KEYBOARD
        and (not folded or bus == USB or bus == M.BLUETOOTH)
end

function M.plain(name)
    return (name:lower():gsub("%W", ""))
end

function M.is_one_of(plain_names, device)
    local without_number = device:gsub("%-%d+$", "")
    return plain_names[M.plain(device)] or plain_names[M.plain(without_number)]
end

return M
