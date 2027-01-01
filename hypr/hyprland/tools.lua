-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Small tools behind keys: magnifier, window to the other screen, peek, all windows away,
-- on-screen keyboard. For all styles; the keys are in windows_keys.lua and keybinds.lua.

local files    = require("utils.files")
local shell    = require("utils.events").tell
local windows  = require("utils.windows")
local minimize = require("hyprland.minimize")
local floating = require("hyprland.floating")

local M = {}

-- The strip of the magnifier has to be where one looks: the pointer keeps its place on the screen, so
-- its place says which part is seen. Hyprland moves there smoothly by itself (animation zoomFactor)
local zoom = 1
local function set_zoom(value)
    zoom = value
    hl.config({ cursor = { zoom_factor = value } })
    require("hyprland.hide_pointer").follow_magnifier()
    local mon, pos = hl.get_active_monitor(), hl.get_cursor_pos()
    local x, y = 0.5, 0.5
    if mon and pos then
        local r = windows.screen(mon)
        x = math.max(0, math.min(1, (pos.x - r.x) / r.w))
        y = math.max(0, math.min(1, (pos.y - r.y) / r.h))
    end
    shell(string.format("magnifier>>%.2f>>%.4f>>%.4f", value, x, y))
end

local function tell_way_out()
    local key_of = require("hyprland.keymap").key_of
    shell(string.format("magnifierbegins>>%s>>%s", key_of("Accessibility|Magnifier: smaller"), key_of("Accessibility|Magnifier: off")))
end

--- by: 1 larger, -1 smaller, 0 off
function M.magnify(by)
    local now = tonumber((hl.get_config("cursor.zoom_factor"))) or zoom
    set_zoom(by == 0 and 1 or math.max(1, math.min(10, now + by * (now < 3 and 0.5 or 1))))
    if now <= 1 and zoom > 1 then tell_way_out() end
end

--- Window to the screen beside this one, at the same place and with the same part of it.
--- After the last screen comes the first, as in Windows
function M.to_screen(by, snap)
    local win = hl.get_active_window()
    if not win or not win.monitor then
        return
    end
    local from  = windows.screen(win.monitor)
    local after = windows.monitor_after(from.name, by)
    if not after or after.name == from.name then
        return
    end
    local to    = windows.screen(after)
    local entry = snap and snap.get_entry(win)
    local zone  = entry and entry.zone or nil
    if snap and tonumber(win.fullscreen) == 1 then
        zone = "maximize"
    end
    if zone and zone ~= "" and snap.snap_zone_to_window(zone, win, to.monitor) then
        windows.focus(win)
        return
    end
    local x, y, w, h = win.at.x - from.x, win.at.y - from.y, win.size.x, win.size.y
    hl.dispatch(hl.dsp.window.move({ window = win, monitor = to.name }))
    if win.floating then
        w, h = math.min(w, to.w), math.min(h, to.h)
        windows.put(win, windows.into({ x = to.x + x / from.w * to.w, y = to.y + y / from.h * to.h, w = w, h = h }, to))
    end
    windows.focus(win)
end

local away = {}
local function put_away(keep)
    away = {}
    for _, win in ipairs(windows.in_sight()) do
        if win.address ~= keep then
            away[#away + 1] = "address:" .. win.address
            minimize.minimize("address:" .. win.address)
        end
    end
end

function M.bring_back()
    local list = away
    away = {}
    for i = #list, 1, -1 do
        if hl.get_window(list[i]) then
            minimize.restore(list[i])
        end
    end
end

function M.minimize_all()
    put_away(nil)
end

--- Win + Home: all but the active one; again, they come back
function M.only_this()
    local win = hl.get_active_window()
    if not win then
        return
    end
    if #windows.in_sight() > 1 then
        put_away(win.address)
    else
        M.bring_back()
        windows.focus(win)
    end
end

local peeking = false
function M.peek(on)
    if on and not peeking and not floating.is_desktop_shown() then
        peeking = true
        floating.show_desktop()
    elseif not on and peeking then
        peeking = false
        floating.restore_desktop()
    end
end

-- These do it themselves
local OWN_FULLSCREEN = { "firefox", "zen", "librewolf", "chrom", "brave", "vivaldi", "opera", "edge", "mpv", "vlc", "haruna", "code", "kitty", "dolphin", "okular", "gwenview", "electron" }
function M.fullscreen()
    local win = hl.get_active_window()
    if not win then
        return
    end
    local class = tostring(win.class or ""):lower()
    for _, name in ipairs(OWN_FULLSCREEN) do
        if class:find(name, 1, true) then
            hl.dispatch(hl.dsp.send_shortcut({ mods = "", key = "F11", window = "activewindow" }))
            return
        end
    end
    require("hyprland.full_screen").toggle()
end

function M.screen_keyboard()
    shell("screenKeyboard>>toggle")
end

local lifted = {}

local function lower_windows()
    for key, was in pairs(lifted) do
        local win = windows.find(key)
        if win and windows.near(windows.rect_of(win), was.put, 2) then
            windows.move(win, was.from.x, was.from.y)
        end
    end
    lifted = {}
end

function M.room_for_keyboard(height)
    if height == 0 then
        return lower_windows()
    end
    local win = hl.get_active_window()
    local screen = win and win.floating and windows.fullscreen(win) == 0 and win.monitor and windows.screen(win.monitor)
    if not screen or lifted[windows.key(win)] then
        return
    end
    local from    = windows.rect_of(win)
    local covered = from.y + from.h - (screen.y + screen.h - height)
    local put     = windows.rect(from.x, math.max(screen.y + screen.reserved.top, from.y - covered), from.w, from.h)
    if covered > 0 and put.y < from.y then
        lifted[windows.key(win)] = { from = from, put = put }
        windows.move(win, put.x, put.y)
    end
end

--- Win + number: "apps" (the Nth of the taskbar) or "desktops", chosen in Settings > Multitasking
function M.numbers()
    return files.read(files.lasting("multitasking.json")).numbers == "desktops" and "desktops" or "apps"
end

return M
