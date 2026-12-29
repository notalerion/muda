-- SPDX-License-Identifier: GPL-3.0-or-later
-- What the user chose in Settings > Mouse, Touchpad, Typing and Pen (shell/profiles/services/inputs.qml).
-- At login from STATE/muda/input.json, and again from there after each change. A missing key: as input.lua has it.
local M = {}

local here = debug.getinfo(1, "S").source:match("^@(.+)/[^/]+$")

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

local swipes = {
    desktops = function(fingers) hl.gesture({ fingers = fingers, direction = "horizontal", action = "workspace" }) end,
    nothing = function() end,
}

function M.apply(text)
    local json = dofile(here .. "/../utils/json.lua")
    local ok, k = pcall(json.decode, text)
    if not ok or type(k) ~= "table" then return false end

    local precision, right = flag(k.precision), flag(k.twoFingerRight)
    local pointer = {
        sensitivity = number(k.speed, -1, 1),
        left_handed = flag(k.leftHanded),
        natural_scroll = flag(k.naturalScroll),
        scroll_factor = number(k.scrollSpeed, 0.1, 5),
        repeat_delay = number(k.repeatDelay, 100, 2000),
        repeat_rate = number(k.repeatRate, 1, 100),
        numlock_by_default = flag(k.numLock),
        touchpad = {
            natural_scroll = flag(k.touchpadNatural),
            scroll_factor = number(k.touchpadScroll, 0.05, 3),
            tap_to_click = flag(k.tapClick),
            tap_and_drag = flag(k.tapDrag),
            disable_while_typing = flag(k.typingOff),
        },
        tablet = {
            left_handed = flag(k.penLeft),
            relative_input = flag(k.penRelative),
            output = type(k.penScreen) == "string" and k.penScreen or nil,
        },
    }
    if precision ~= nil then pointer.accel_profile = precision and "adaptive" or "flat" end
    -- Two fingers are the right button, or the lower right corner is
    if right ~= nil then pointer.touchpad.clickfinger_behavior = right end
    if next(pointer.touchpad) == nil then pointer.touchpad = nil end
    if next(pointer.tablet) == nil then pointer.tablet = nil end
    if next(pointer) ~= nil then pcall(hl.config, { input = pointer }) end

    -- The touchpad has a speed of its own, and can be off
    local speed, on = number(k.touchpadSpeed, -1, 1), flag(k.touchpad)
    if speed or on ~= nil then
        local names = {}
        for _, name in ipairs(type(k.touchpads) == "table" and k.touchpads or {}) do names[tostring(name)] = true end
        for _, d in ipairs(hl.get_devices and hl.get_devices() or {}) do
            if d.name and is_touchpad(d.name) then names[d.name] = true end
        end
        for name in pairs(names) do
            pcall(hl.device, { name = name, sensitivity = speed, enabled = on })
        end
    end

    -- Only when chosen: gestures.lua has its own
    -- Which swipes there are now; a reload of the configuration starts anew
    if not _G.MUDA_SWIPES then
        local known, vars = pcall(require, "variables")
        _G.MUDA_SWIPES = known and { [vars.workspaceSwipeFingers] = true } or {}
    end
    local set = _G.MUDA_SWIPES
    for fingers, choice in pairs({ [3] = k.threeFingers, [4] = k.fourFingers }) do
        if swipes[choice] then
            -- Removing one that is not there is an error on the screen, also inside pcall
            if set[fingers] then
                pcall(hl.gesture, { fingers = fingers, direction = "horizontal", action = "unset" })
            end
            pcall(swipes[choice], fingers)
            set[fingers] = choice == "desktops"
        end
    end
    return true
end

function M.load()
    local state = os.getenv("XDG_STATE_HOME") or ((os.getenv("HOME") or "") .. "/.local/state")
    local f = io.open(state .. "/muda/input.json", "r")
    if not f then return end
    local text = f:read("a")
    f:close()
    M.apply(text)
end

return M
