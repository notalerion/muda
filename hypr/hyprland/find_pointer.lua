-- SPDX-License-Identifier: GPL-3.0-or-later
-- Where is the pointer: Ctrl pressed and let go alone, and the shell draws rings around it (shell/services/FindPointer.qml).
-- New: looked at the plugin dynamic-cursors, which only makes the pointer large when it is shaken, and hyprland-plugins, which has nothing for it.

local events  = require("utils.events")
local files   = require("utils.files")
local windows = require("utils.windows")
local compose = require("hyprland.compose_key")
local hidden  = require("hyprland.hide_pointer")

local M = {}

local PRESSED    = 1
local CTRL       = { [37] = true, [105] = true }
local LONGEST_TAP_MS = 500

local listening = {}
local held, alone, pressed_at = {}, false, 0

local function spoil()
    alone = false
end

local function show()
    local place = windows.pointer_place()
    if place and not windows.fills_the_screen(hl.get_active_window()) then
        hidden.show_for_a_moment()
        events.tell("findPointer", place)
    end
end

local function on_key(code, time, state)
    if state == PRESSED then
        alone = CTRL[code] == true and next(held) == nil and not compose.is_key(code)
        held[code] = true
        pressed_at = time
        return
    end
    held[code] = nil
    if alone and CTRL[code] then
        alone = false
        if time - pressed_at <= LONGEST_TAP_MS then show() end
    end
end

function M.set(on)
    for _, each in ipairs(listening) do each:remove() end
    listening, held, alone = {}, {}, false
    if not on then return end
    listening[1] = hl.on("input.keyboard.key", on_key)
    for _, buttons in ipairs({ events.CLICKS, events.WHEEL }) do
        table.move(events.overhear(buttons, spoil, "Ctrl with the mouse is not Ctrl alone"), 1, #buttons, #listening + 1, listening)
    end
end

function M.start()
    M.set(files.read(files.lasting("find-pointer.json")).on == true)
end

return M
