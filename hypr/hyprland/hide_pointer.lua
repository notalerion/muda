-- SPDX-License-Identifier: GPL-3.0-or-later
-- When the pointer is not drawn: while one types, and when it rests (Settings > Mouse, kept by input_kept.lua).
-- New: looked at cursor:hide_on_key_press of Hyprland, which any key sets off, also a shortcut, a volume key and
-- the keys of a game. So it is switched on here by a key that writes, and off again once the pointer has moved.

local windows      = require("utils.windows")
local writing_keys = require("utils.writing_keys")
local pointer_keys = require("hyprland.pointer_keys")

local M = {}

local PRESSED        = 1
local LOOK_MS        = 200
local LOOKS_WITHOUT_A_KEY = 150
local SHOWN_MS       = 1000
local LONGEST_REST_S = 60
local KEYBOARD_ON_SCREEN = "muda-screen-keyboard"

local rest = 0
local listener, looking
local held, typed_at = {}, nil
local looks_left = 0

local function magnified()
    return (tonumber((hl.get_config("cursor.zoom_factor"))) or 1) > 1
end

local function set_rest(seconds)
    hl.config({ cursor = { inactive_timeout = seconds } })
end

local function screen_keyboard_open()
    for _, layer in ipairs(hl.get_layers()) do
        if layer.namespace == KEYBOARD_ON_SCREEN then return true end
    end
    return false
end

local function plays(win)
    return windows.fills_the_screen(win) or win ~= nil and windows.has_tag(win, "game")
end

local function pointer_is_needed()
    return pointer_keys.moves() or magnified() or plays(hl.get_active_window()) or screen_keyboard_open()
end

local function stop_hiding()
    if looking then looking:set_enabled(false) end
    looks_left, typed_at = 0, nil
    hl.config({ cursor = { hide_on_key_press = false } })
end

local function stop_once_moved()
    local now = hl.get_cursor_pos()
    if typed_at and now and (now.x ~= typed_at.x or now.y ~= typed_at.y) then stop_hiding() end
end

local function look()
    looks_left = looks_left - 1
    if looks_left <= 0 then looking:set_enabled(false) end
    stop_once_moved()
end

local function keep_looking()
    local rested = looks_left <= 0
    looks_left = LOOKS_WITHOUT_A_KEY
    if not looking then
        looking = hl.timer(look, { timeout = LOOK_MS, type = "repeat" })
    elseif rested then
        looking:set_enabled(true)
    end
end

local function on_key(code, _, state)
    if typed_at and looks_left <= 0 then stop_once_moved() end
    if typed_at then keep_looking() end
    if writing_keys.MAKES_A_SHORTCUT[code] then
        held[code] = state == PRESSED or nil
        return
    end
    if state ~= PRESSED or not writing_keys.WRITES[code] or next(held) then return end
    if pointer_is_needed() then
        if typed_at then stop_hiding() end
        return
    end
    if not typed_at then hl.config({ cursor = { hide_on_key_press = true } }) end
    typed_at = hl.get_cursor_pos()
    keep_looking()
end

function M.set(typing, rest_seconds)
    rest = math.max(0, math.min(LONGEST_REST_S, tonumber(rest_seconds) or 0))
    if listener then listener:remove() end
    listener, held = nil, {}
    stop_hiding()
    if typing then listener = hl.on("input.keyboard.key", on_key) end
    M.follow_magnifier()
end

function M.follow_magnifier()
    if magnified() then stop_hiding() end
    set_rest(magnified() and 0 or rest)
end

function M.show_for_a_moment()
    stop_hiding()
    set_rest(0)
    local at = hl.get_cursor_pos()
    if at then hl.dispatch(hl.dsp.cursor.move({ x = at.x, y = at.y })) end
    if rest > 0 then hl.timer(M.follow_magnifier, { timeout = SHOWN_MS, type = "oneshot" }) end
end

return M
