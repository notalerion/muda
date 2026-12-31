-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Small tools behind keys: magnifier, window to the other screen, peek, all windows away,
-- on-screen keyboard. For all styles; the keys are in windows_keys.lua and keybinds.lua.

local json     = require("utils.json")
local minimize = require("hyprland.minimize")
local floating = require("hyprland.floating")

local M = {}

local function shell(text)
    hl.dispatch(hl.dsp.event("muda-shell>>" .. text))
end

-- The strip of the magnifier has to be where one looks: the pointer keeps its place on the screen, so
-- its place says which part is seen. Hyprland moves there smoothly by itself (animation zoomFactor)
local zoom = 1
local rect
local function set_zoom(value)
    zoom = value
    hl.config({ cursor = { zoom_factor = value } })
    local mon, pos = hl.get_active_monitor(), hl.get_cursor_pos()
    local x, y = 0.5, 0.5
    if mon and pos then
        local r = rect(mon)
        x = math.max(0, math.min(1, (pos.x - r.x) / r.w))
        y = math.max(0, math.min(1, (pos.y - r.y) / r.h))
    end
    shell(string.format("magnifier>>%.2f>>%.4f>>%.4f", value, x, y))
end

--- by: 1 larger, -1 smaller, 0 off
function M.magnify(by)
    local now = tonumber((hl.get_config("cursor.zoom_factor"))) or zoom
    set_zoom(by == 0 and 1 or math.max(1, math.min(10, now + by * (now < 3 and 0.5 or 1))))
end

function rect(mon)
    local scale = mon.scale or 1
    local w, h = mon.width / scale, mon.height / scale
    if (tonumber(mon.transform) or 0) % 2 == 1 then
        w, h = h, w
    end
    local at = mon.position or mon
    return { x = at.x or mon.x, y = at.y or mon.y, w = w, h = h }
end

--- Window to the screen beside this one, at the same place and with the same part of it.
--- After the last screen comes the first, as in Windows
function M.to_screen(by, snap)
    local win = hl.get_active_window()
    if not win or not win.monitor then
        return
    end
    local screens = {}
    for _, mon in ipairs(hl.get_monitors()) do
        screens[#screens + 1] = { mon = mon, r = rect(mon) }
    end
    if #screens < 2 then
        return
    end
    table.sort(screens, function(a, b)
        return a.r.x < b.r.x or (a.r.x == b.r.x and a.r.y < b.r.y)
    end)
    local at = 1
    for i, s in ipairs(screens) do
        if s.mon.name == win.monitor.name then
            at = i
        end
    end
    local from, to = screens[at], screens[(at - 1 + by) % #screens + 1]
    local entry = snap and snap.get_entry(win)
    local zone  = entry and entry.zone or nil
    if snap and tonumber(win.fullscreen) == 1 then
        zone = "maximize"
    end
    if zone and zone ~= "" and snap.snap_zone_to_window(zone, win, to.mon) then
        hl.dispatch(hl.dsp.focus({ window = win }))
        return
    end
    local x, y, w, h = win.at.x - from.r.x, win.at.y - from.r.y, win.size.x, win.size.y
    hl.dispatch(hl.dsp.window.move({ window = win, monitor = to.mon.name }))
    if win.floating then
        w, h = math.min(w, to.r.w), math.min(h, to.r.h)
        local room = function(a, size, all) return math.max(0, math.min(a, all - size)) end
        local nx = room(x / from.r.w * to.r.w, w, to.r.w)
        local ny = room(y / from.r.h * to.r.h, h, to.r.h)
        hl.dispatch(hl.dsp.window.resize({ window = win, x = math.floor(w), y = math.floor(h), relative = false }))
        hl.dispatch(hl.dsp.window.move({ window = win, x = math.floor(to.r.x + nx), y = math.floor(to.r.y + ny), relative = false }))
    end
    hl.dispatch(hl.dsp.focus({ window = win }))
end

-- Windows that can be put away: those on a visible desktop
local function open_windows()
    local out = {}
    for _, win in ipairs(hl.get_windows()) do
        local ws = win.workspace
        local shown = ws and not ws.special and win.monitor and win.monitor.active_workspace
            and win.monitor.active_workspace.id == ws.id
        if win.mapped ~= false and shown and not win.pinned then
            out[#out + 1] = win
        end
    end
    return out
end

local away = {}
local function put_away(keep)
    away = {}
    for _, win in ipairs(open_windows()) do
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
    if #open_windows() > 1 then
        put_away(win.address)
    else
        M.bring_back()
        hl.dispatch(hl.dsp.focus({ window = win }))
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
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen" }))
end

function M.screen_keyboard()
    hl.dispatch(hl.dsp.exec_cmd(
        "pkill -x wvkbd-mobintl || pkill -x squeekboard || { command -v wvkbd-mobintl >/dev/null && exec wvkbd-mobintl -L 320; } "
        .. "|| exec squeekboard || notify-send -a Keyboard -i input-keyboard 'On-screen keyboard' 'It needs the program wvkbd or squeekboard'"))
end

--- Win + number: "apps" (the Nth of the taskbar) or "desktops", chosen in Settings > Multitasking
function M.numbers()
    local state = os.getenv("XDG_STATE_HOME")
    local file = io.open((state and state ~= "" and state or (os.getenv("HOME") or "") .. "/.local/state") .. "/muda/multitasking.json")
    if not file then
        return "apps"
    end
    local ok, data = pcall(json.decode, file:read("a"))
    file:close()
    return ok and type(data) == "table" and data.numbers == "desktops" and "desktops" or "apps"
end

return M
