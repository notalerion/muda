-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- The touch screen off (Settings, kept by input_kept.lua), but never for somebody who has nothing else to press with.
-- New: looked at the switch of the touchpad in input_kept.lua. One switch for all touch screens needs no names, so it holds before a device is there.

local files   = require("utils.files")
local devices = require("utils.input_devices")
local turned  = require("hyprland.turned")
local has     = devices.has

local M = {}

-- https://github.com/torvalds/linux/blob/master/include/uapi/linux/input-event-codes.h
local BTN_LEFT, BTN_TOOL_FINGER = 272, 325
local REL_X, ABS_MT_POSITION_X, PROP_POINTER, PROP_DIRECT = 0, 53, 0, 1
local TRIAL = 18

local state_path = files.session("muda-touch-screen.json")
local fold_path  = files.session("muda-fold.json")

local function is_mouse(block)
    return has(block, "REL", REL_X) and has(block, "KEY", BTN_LEFT)
end

local function is_touchpad(block)
    return has(block, "PROP", PROP_POINTER) and has(block, "KEY", BTN_TOOL_FINGER)
end

local function is_touched_glass(block)
    return has(block, "PROP", PROP_DIRECT) and has(block, "ABS", ABS_MT_POSITION_X)
end

local function product_of(block)
    return block:match("Vendor=%x+ Product=%x+") or ""
end

local function in_use(blocks, pads_on, folded)
    local found, glass, dead_pad = {}, {}, {}
    for _, block in ipairs(blocks) do
        if is_touched_glass(block) then glass[product_of(block)] = true end
        if not pads_on and is_touchpad(block) then dead_pad[product_of(block)] = true end
    end
    for _, block in ipairs(blocks) do
        local product = product_of(block)
        local points  = not dead_pad[product] and (is_mouse(block) or is_touchpad(block))
        local types   = devices.is_keyboard(block)
        if devices.in_reach(block, folded) and not glass[product] and (types or points) then
            found[#found + 1] = { types = types, points = points, bluetooth = block:match("I: Bus=(%x+)") == devices.BLUETOOTH and block:match("U: Uniq=([%x:]+)") }
        end
    end
    return found
end

local function only_bluetooth(ways)
    local kinds = {}
    for _, way in ipairs(ways) do
        if not way.bluetooth then return {} end
        local address = way.bluetooth:upper()
        local kind    = way.types and way.points and "both" or way.types and "keyboard" or "mouse"
        kinds[address] = (kinds[address] == nil or kinds[address] == kind) and kind or "both"
    end
    return kinds
end

local net = require("utils.countdown")()

local function set_net(trial)
    if not trial then
        net.stop()
    elseif not net.runs() then
        net.start(TRIAL * 1000, function() hl.config({ input = { touchdevice = { enabled = true } } }) end)
    end
end

function M.follow(kept)
    local blocks = devices.blocks()
    local parts  = turned.parts_of(blocks)
    local folded = #parts.switches > 0 and files.read(fold_path).folded == true
    local ways   = in_use(blocks, kept.touchpad ~= false, folded)
    local needed = #ways == 0
    hl.config({ input = { touchdevice = { enabled = needed or kept.touchScreen ~= false } } })
    set_net(kept.touchTrial == true)
    files.write(state_path, { version = 1, there = parts.touch, needed = needed, bluetooth = parts.touch and {} or only_bluetooth(ways) })
end

return M
