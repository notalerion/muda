-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Touch and pen lie under the picture of the built-in screen however it is turned, and the shell learns whether this
-- computer is folded over (shell/profiles/services/rotation.qml).
-- New: looked at https://github.com/wisonye/iio-hyprland, which turns every touch device and tablet, also a drawing pad beside the screen

local files   = require("utils.files")
local devices = require("utils.input_devices")
local screens = require("utils.screens")
local windows = require("utils.windows")

local M = {}

local PROP_DIRECT, ABS_MT_POSITION_X, SW_LID, SW_TABLET_MODE = 1, 53, 0, 1 -- https://github.com/torvalds/linux/blob/master/include/uapi/linux/input-event-codes.h

local fold_path = files.session("muda-fold.json")
local glass     = {}
local given     = 0

function M.parts_of(blocks)
    local out = { glass = {}, switches = {}, touch = false }
    for _, block in ipairs(blocks) do
        local name = block:match('N: Name="(.-)"\n')
        if name and block:find("B: ABS=", 1, true) and devices.has(block, "PROP", PROP_DIRECT) then
            out.glass[devices.plain(name)] = true
            out.touch = out.touch or devices.has(block, "ABS", ABS_MT_POSITION_X)
        end
        -- Hyprland names the device, not which of its switches it was: https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/managers/input/InputManager.cpp#L2151
        if name and devices.has(block, "SW", SW_TABLET_MODE) and not devices.has(block, "SW", SW_LID) and not name:find("+", 1, true) then
            out.switches[#out.switches + 1] = name
        end
    end
    return out
end

local function follow()
    for _, screen in ipairs(windows.monitors()) do
        if screens.is_panel(screen.name) and screen.transform ~= given then
            given = screen.transform
            for _, device in ipairs(hl.get_devices()) do
                if device.name and devices.is_one_of(glass, device.name) then hl.device({ name = device.name, transform = given }) end
            end
        end
    end
end

function M.start()
    local parts = M.parts_of(devices.blocks())
    glass = parts.glass
    if not next(glass) then return end

    local function tell(folded)
        files.write(fold_path, { version = 1, touch = parts.touch, folded = folded })
    end
    if #parts.switches == 0 then
        tell(true)
    elseif not files.exists(fold_path) then
        tell(false)
    end
    for _, name in ipairs(parts.switches) do
        hl.bind("switch:on:" .. name, function() tell(true) end, { locked = true })
        hl.bind("switch:off:" .. name, function() tell(false) end, { locked = true })
    end

    hl.on("monitor.layout_changed", follow)
    hl.on("hyprland.start", function()
        given = 0
        follow()
    end)
    follow()
end

return M
