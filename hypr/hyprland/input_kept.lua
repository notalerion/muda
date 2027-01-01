-- SPDX-License-Identifier: GPL-3.0-or-later
-- What the user chose in Settings > Mouse, Touchpad, Touch screen, Typing and Pen (shell/profiles/services/inputs.qml).
-- At login from STATE/muda/input.json, and again from there after each change. A missing key: as input.lua has it.
local M = {}

local files = require("utils.files")
local json  = require("utils.json")

local function number(v, low, high)
    v = tonumber(v)
    return v and math.max(low, math.min(high, v)) or nil
end

local function flag(v)
    if type(v) == "boolean" then return v end
end

local function is_touchpad(name)
    name = name:lower()
    return name:find("touchpad", 1, true) or name:find("trackpad", 1, true)
end

local function touchpads()
    local out = {}
    for _, d in ipairs(hl.get_devices() or {}) do
        if d.name and is_touchpad(d.name) then out[d.name] = true end
    end
    return out
end

local POINTER = { "sensitivity", "accel_profile", "left_handed", "natural_scroll", "scroll_factor", "scroll_method", "scroll_button" }
local MIDDLE, LAST_BUTTON = 274, 279
-- Two devices of one name are NAME and NAME-1 in the order they came: getNameForNewDevice,
-- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/managers/input/InputManager.cpp#L2180
local ENDINGS = { "-1", "-2", "" }

local AS_THE_DEVICE_COMES = ""
local function scroll_method(button)
    return button and (button >= MIDDLE and "on_button_down" or AS_THE_DEVICE_COMES)
end

local function pointer_of(k)
    local precision = flag(k.precision)
    local button = number(k.holdScroll, 0, LAST_BUTTON)
    return {
        sensitivity = number(k.speed, -1, 1),
        accel_profile = precision ~= nil and (precision and "adaptive" or "flat") or nil,
        left_handed = flag(k.leftHanded),
        natural_scroll = flag(k.naturalScroll),
        scroll_factor = number(k.scrollSpeed, 0.1, 5),
        scroll_method = scroll_method(button),
        scroll_button = button,
    }
end

-- A value of a device is only cleared by a reload, so one that is as all again is given those for all:
-- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/lua/bindings/LuaBindingsConfigRules.cpp#L1020
local function set_own_mice(own)
    local wanted = {}
    for _, ending in ipairs(ENDINGS) do
        for name, values in pairs(own) do
            if type(name) == "string" and type(values) == "table" and not is_touchpad(name) then
                wanted[name .. ending] = pointer_of(values)
            end
        end
    end
    local given = _G._muda_own_mice or {}
    _G._muda_own_mice = given
    for name in pairs(wanted) do given[name] = true end
    for name in pairs(given) do
        local device = wanted[name] or {}
        for _, key in ipairs(POINTER) do
            if device[key] == nil then device[key] = (hl.get_config("input." .. key)) end
        end
        device.name = name
        pcall(hl.device, device)
    end
end

function M.apply(text)
    local ok, k = pcall(json.decode, text)
    if not ok or type(k) ~= "table" then return false end

    local right = flag(k.twoFingerRight)
    local pointer = pointer_of(k)
    -- Hyprland refuses "" for all devices, only a reload brings it back (inputs.qml):
    -- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/values/ConfigValues.cpp#L375
    if pointer.scroll_method == AS_THE_DEVICE_COMES then pointer.scroll_method = nil end
    pointer.repeat_delay = number(k.repeatDelay, 100, 2000)
    pointer.repeat_rate = number(k.repeatRate, 1, 100)
    pointer.numlock_by_default = flag(k.numLock)
    pointer.touchpad = {
        natural_scroll = flag(k.touchpadNatural),
        scroll_factor = number(k.touchpadScroll, 0.05, 3),
        tap_to_click = flag(k.tapClick),
        tap_and_drag = flag(k.tapDrag),
        disable_while_typing = flag(k.typingOff),
    }
    pointer.tablet = {
        left_handed = flag(k.penLeft),
        relative_input = flag(k.penRelative),
        output = type(k.penScreen) == "string" and k.penScreen or nil,
    }
    -- Two fingers are the right button, or the lower right corner is
    if right ~= nil then pointer.touchpad.clickfinger_behavior = right end
    if next(pointer.touchpad) == nil then pointer.touchpad = nil end
    if next(pointer.tablet) == nil then pointer.tablet = nil end
    if next(pointer) ~= nil then pcall(hl.config, { input = pointer }) end

    pcall(hl.config, { misc = { middle_click_paste = k.middlePaste == true } })

    set_own_mice(type(k.ownMice) == "table" and k.ownMice or {})

    -- The touchpad has a speed of its own, and can be off
    local speed, on = number(k.touchpadSpeed, -1, 1), flag(k.touchpad)
    if speed or on ~= nil then
        local names = touchpads()
        for _, name in ipairs(type(k.touchpads) == "table" and k.touchpads or {}) do names[tostring(name)] = true end
        for name in pairs(names) do
            pcall(hl.device, { name = name, sensitivity = speed, enabled = on })
        end
    end

    require("hyprland.touch_screen").follow(k)
    pcall(require("hyprland.laptop_keys").follow, k)

    local there, touch = pcall(require, "hyprland.touch")
    if there then touch.sideways({ ["3side"] = k.threeFingers, ["4side"] = k.fourFingers }) end
    require("hyprland.hide_pointer").set(k.hideTyping ~= false, k.hideResting)
    return true
end

function M.load()
    if not M.apply(files.text(files.lasting("input.json")) or "{}") then M.apply("{}") end
end

return M
