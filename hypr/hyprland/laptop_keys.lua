-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- The keyboard of a laptop rests while another one is used (Settings > Known screens and places, kept by input_kept.lua).
-- It rests only after a Space came from the other one: many mice say they are a keyboard too. It is back when the other one
-- goes, and when Escape is held on it: a receiver stays plugged in when the battery of its keyboard is empty.
-- New: looked at `enabled` of hl.device, which takes the keys for volume and brightness along, and at keyd, which needs root

local files   = require("utils.files")
local devices = require("utils.input_devices")

local M = {}

local I8042, I2C, SPI = "0011", "0018", "001c" -- https://github.com/torvalds/linux/blob/master/include/uapi/linux/input.h
local BUILT_IN        = { [I8042] = true, [I2C] = true, [SPI] = true }
local SW_LID          = 0
local ESCAPE, SPACE   = "code:9", "code:65"
local ESCAPE_HELD_MS  = 3000
-- Never entered: a catchall is only taken in a submap, https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/lua/bindings/LuaBindingsToplevel.cpp#L82
local SUBMAP          = "mudalaptopkeys"

local state_path = files.session("muda-laptop-keys.json")
local quiet_path = files.session("muda-laptop-keys.xkb")

local wanted   = false
local proven   = {}
local resting  = {}
local bound    = ""
local binds    = {}
local told     = ""
local listener
local escaping = require("utils.countdown")()
local looked_at = 0

for _, name in ipairs(files.read(state_path).proven or {}) do proven[name] = true end

local function kinds_of(blocks)
    local own, other, lid = {}, {}, false
    for _, block in ipairs(blocks) do
        local bus, name = block:match("I: Bus=(%x+)"), block:match('N: Name="(.-)"\n')
        lid = lid or devices.has(block, "SW", SW_LID)
        if name and devices.is_keyboard(block) then
            if BUILT_IN[bus] then
                own[devices.plain(name)] = true
            elseif devices.in_reach(block, true) then
                other[devices.plain(name)] = true
            end
        end
    end
    return lid and own or {}, other
end

local function plugged_in()
    local own_kind, other_kind = kinds_of(devices.blocks())
    local own, other, layout = {}, {}, nil
    for _, device in ipairs(hl.get_devices()) do
        if device.type == "keyboard" and device.name then
            if devices.is_one_of(own_kind, device.name) then
                own[#own + 1] = device.name
            elseif devices.is_one_of(other_kind, device.name) then
                other[#other + 1] = device.name
                layout = layout or device.active_keymap
            end
        end
    end
    return own, other, layout
end

local function keymap_of_media_keys(layout)
    return string.format([[
xkb_keymap {
    xkb_keycodes { include "evdev+aliases(qwerty)" };
    xkb_types { include "complete" };
    xkb_compat { include "complete" };
    xkb_symbols { include "inet(evdev)" name[Group1] = "%s"; };
};
]], (layout or ""):gsub('[%c"\\]', ""))
end

local function let_rest(name)
    hl.device({ name = name, kb_file = quiet_path, resolve_binds_by_sym = true })
end

local function wake(name)
    hl.device({ name = name, kb_file = hl.get_config("input.kb_file") or "", resolve_binds_by_sym = hl.get_config("input.resolve_binds_by_sym") == true })
end

local function set_resting(names, layout)
    local next_ones = {}
    for _, name in ipairs(names) do next_ones[name] = true end
    if next(next_ones) and not next(resting) and not files.put(quiet_path, keymap_of_media_keys(layout)) then return end
    for name in pairs(resting) do
        if not next_ones[name] then wake(name) end
    end
    for name in pairs(next_ones) do
        if not resting[name] then let_rest(name) end
    end
    resting = next_ones
end

local function give_back()
    proven = {}
    M.look()
end

local function on_escape()
    escaping.start(ESCAPE_HELD_MS, give_back)
end

local function on_other(name)
    if proven[name] then return end
    proven[name] = true
    M.look()
end

local function bind(key, act, name, more)
    local flags = { locked = true, ignore_mods = true, dont_inhibit = true, submap_universal = true, device = { inclusive = true, list = { name } } }
    for flag, value in pairs(more or {}) do flags[flag] = value end
    binds[#binds + 1] = hl.bind(key, act, flags)
end

local function listen_to(others, rests)
    local wish = table.concat(others, "\n") .. "\n\n" .. table.concat(rests, "\n")
    if wish == bound then return end
    bound = wish
    escaping.stop()
    for _, each in ipairs(binds) do each:remove() end
    binds = {}
    for _, name in ipairs(others) do
        bind(SPACE, function() on_other(name) end, name, { non_consuming = true, transparent = true })
    end
    for _, name in ipairs(rests) do
        hl.define_submap(SUBMAP, function() bind("catchall", function() end, name) end)
        bind(ESCAPE, on_escape, name)
        bind(ESCAPE, escaping.stop, name, { release = true })
    end
end

local function tell(there, rests)
    local names = {}
    for name in pairs(proven) do names[#names + 1] = name end
    table.sort(names)
    local now = table.concat({ tostring(there), tostring(rests), table.unpack(names) }, "\n")
    if now == told then return end
    told = now
    files.write(state_path, { version = 1, there = there, rests = rests, proven = #names > 0 and names or nil })
end

function M.look()
    looked_at = os.time()
    local own, others, layout = plugged_in()
    local still = {}
    for _, name in ipairs(others) do still[name] = wanted and proven[name] or nil end
    proven = still
    local rests = next(proven) and own or {}
    set_resting(rests, layout)
    listen_to(wanted and #own > 0 and others or {}, rests)
    tell(#own > 0, #rests > 0)
end

-- No event for a keyboard that comes or goes, the shell says it and else the next key: https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/lua/LuaEventHandler.cpp#L288
local function on_key()
    if os.time() ~= looked_at then M.look() end
end

function M.follow(kept)
    wanted = kept.laptopKeysRest == true
    if wanted and not listener then
        listener = hl.on("input.keyboard.key", on_key)
    elseif listener and not wanted then
        listener:remove()
        listener = nil
    end
    M.look()
end

return M
