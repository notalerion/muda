-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Keys of Windows 11, for the windows style (profiles/windows.lua) and for a running foreign
-- session (tools/live/keys.lua). The shell is asked through Hyprland's event socket, at once;
-- `qs ipc` starts a program for every key and takes over a second when the machine is busy.
-- Win, Win+E, N, L, Tab of groups and Ctrl+Shift+Esc are in keybinds.lua for all styles.

local repeating = { repeating = true }
local tools     = require("hyprland.tools")
local desktops  = require("hyprland.desktops")
local menu      = require("hyprland.window_menu")
local switcher  = require("hyprland.switcher")

local function shell(text)
    return hl.dsp.event("muda-shell>>" .. text)
end

--- Keys that the nothing style has too
local function shared()
    return {
        { "SUPER + K",             shell("toggle>>cast"), nil, "System|Show the screen on a television" },
        { "SUPER + V",             shell("toggle>>clipboard"), nil, "Text|Clipboard history" },
        { "SUPER + Period",        shell("toggle>>emoji"), nil, "Text|Emoji, symbols and kaomoji" },
        { "SUPER + Semicolon",     shell("toggle>>emoji"), nil, "Text|Emoji, symbols and kaomoji" },
        { "SUPER + Space",         shell("event>>layouts.next"), nil, "Text|Next keyboard layout" },
        { "SUPER + SHIFT + Space", shell("event>>layouts.prev"), nil, "Text|Previous keyboard layout" },
        { "SUPER + SHIFT + Slash", shell("toggle>>shortcuts"), nil, "System|All shortcuts" },
        { "SUPER + Equal",         function() tools.magnify(1) end, repeating, "Accessibility|Magnifier: larger" },
        { "SUPER + KP_Add",        function() tools.magnify(1) end, repeating, "Accessibility|Magnifier: larger" },
        { "SUPER + Minus",         function() tools.magnify(-1) end, repeating, "Accessibility|Magnifier: smaller" },
        { "SUPER + KP_Subtract",   function() tools.magnify(-1) end, repeating, "Accessibility|Magnifier: smaller" },
        { "SUPER + Escape",        function() tools.magnify(0) end, nil, "Accessibility|Magnifier: off" },
        { "CTRL + SUPER + O",      function() tools.screen_keyboard() end, nil, "Accessibility|On-screen keyboard" },
        { "ALT + TAB",             function() switcher.step(1) end, repeating, "Windows|Next window" },
        { "SHIFT + ALT + TAB",     function() switcher.step(-1) end, repeating, "Windows|Previous window" },
        { "ALT + ALT_L",           switcher.release, { release = true, non_consuming = true, ignore_mods = true, transparent = true } },
    }
end

local M = { shared = shared }

function M.tiling_keys_unknown_to_windows()
    local keys = {
        "SUPER + mouse:273",
        "SUPER + mouse_down", "SUPER + mouse_up", "SUPER + Page_Down", "SUPER + Page_Up",
        "CTRL + SUPER + mouse_down", "CTRL + SUPER + mouse_up",
        "SUPER + ALT + mouse_down", "SUPER + ALT + mouse_up", "SUPER + ALT + Page_Down", "SUPER + ALT + Page_Up",
        "CTRL + SUPER + SHIFT + Right", "CTRL + SUPER + SHIFT + Left", "CTRL + SUPER + ALT + Right", "CTRL + SUPER + ALT + Left",
        "SUPER + ALT + S", "CTRL + SUPER + SHIFT + Up", "CTRL + SUPER + SHIFT + Down",
        "CTRL + ALT + TAB", "CTRL + SHIFT + ALT + TAB", "SUPER + SHIFT + Comma",
        "SUPER + ALT + Left", "SUPER + ALT + Right", "SUPER + ALT + Up", "SUPER + ALT + Down",
        "SUPER + SHIFT + Minus", "SUPER + SHIFT + Equal",
        "CTRL + SUPER + Backslash", "CTRL + SUPER + ALT + Backslash", "SUPER + ALT + Backslash",
        "CTRL + SUPER + T", "SUPER + F", "SUPER + ALT + F", "SUPER + ALT + Space", "SUPER + H", "SUPER + SHIFT + H",
    }
    for i = 0, 9 do
        for _, mods in ipairs({ "CTRL + SUPER", "SUPER + ALT", "CTRL + SUPER + ALT" }) do
            keys[#keys + 1] = mods .. " + " .. i
        end
    end
    return keys
end

--- List of { key, action, flags, "Group|What it does" }
function M.windows(snap, floating)
    local keys = shared()
    local function add(...)
        keys[#keys + 1] = { ... }
    end
    add("SUPER + A", shell("toggle>>quickSettings"), nil, "System|Quick settings")
    add("SUPER + I", hl.dsp.global("caelestia:nexus"), nil, "System|Settings")
    add("SUPER + U", shell("settings>>accessibility"), nil, "Accessibility|Accessibility settings")
    add("SUPER + Pause", shell("settings>>about"), nil, "System|About this computer")
    add("SUPER + S", hl.dsp.global("caelestia:launcherMeant"), nil, "System|Search") -- Search is the Start menu here
    add("SUPER + Q", hl.dsp.global("caelestia:launcherMeant"), nil, "System|Search")
    add("SUPER + R", shell("toggle>>run"), nil, "System|Run")
    add("SUPER + W", shell("toggle>>widgets"), nil, "System|Widgets")
    add("SUPER + SHIFT + S", shell("capture>>region"), nil, "System|Screenshot of a part of the screen")
    add("Print", shell("capture>>region"), nil, "System|Screenshot of a part of the screen")
    add("SUPER + SHIFT + R", shell("capture>>record-region"), nil, "System|Record a part of the screen, or stop")
    add("SUPER + G", shell("toggle>>recorder"), nil, "System|Game Bar: record, sound and performance")
    add("SUPER + ALT + R", shell("capture>>record"), nil, "System|Record the screen, or stop")
    add("SUPER + ALT + G", shell("capture>>replay"), nil, "System|Save the last 30 seconds")
    add("SUPER + X", function()
        local monitor = hl.get_active_monitor()
        if monitor then
            hl.dispatch(shell("event>>start.menu " .. monitor.name))
        end
    end, nil, "System|Menu of the Start button")

    add("SUPER + Tab", shell("toggle>>taskView"), nil, "Desktops|Task View")
    add("SUPER + D", function() floating.show_desktop() end, nil, "Desktops|Show the desktop, and back")
    add("SUPER + Comma", function() tools.peek(true) end, nil, "Desktops|Look at the desktop while held")
    add("SUPER + Comma", function() tools.peek(false) end, { release = true, ignore_mods = true, non_consuming = true }) -- else no comma can be written

    add("ALT + Escape", switcher.escape, repeating, "Windows|Through the windows in order")
    add("ALT + Space", function() menu.open_active() end, nil, "Windows|Menu of the window")
    add("ALT + F4", function()
        -- On the bare desktop Windows asks whether to shut down
        hl.dispatch(hl.get_active_window() and hl.dsp.window.close() or shell("toggle>>power"))
    end, nil, "Windows|Close the window")
    add("F11", function() tools.fullscreen() end, nil, "Windows|Full screen")
    add("SUPER + Z", shell("toggle>>snap"), nil, "Windows|Snap layouts")
    add("SUPER + M", function() tools.minimize_all() end, nil, "Windows|Minimize all windows")
    add("SUPER + SHIFT + M", function() tools.bring_back() end, nil, "Windows|Bring the minimized windows back")
    add("SUPER + Home", function() tools.only_this() end, nil, "Windows|Minimize all but this window")
    add("SUPER + SHIFT + left", function() tools.to_screen(-1, snap) end, nil, "Windows|To the screen at the left")
    add("SUPER + SHIFT + right", function() tools.to_screen(1, snap) end, nil, "Windows|To the screen at the right")
    add("SUPER + SHIFT + up", function() floating.show_edge("up") end, nil, "Windows|Upper edge of a window taller than the screen")
    add("SUPER + SHIFT + down", function() floating.show_edge("down") end, nil, "Windows|Lower edge of a window taller than the screen")
    local about = { left = "Snap to the left", right = "Snap to the right", up = "Maximize", down = "Restore, then minimize" }
    for _, direction in ipairs({ "left", "right", "up", "down" }) do
        add("SUPER + " .. direction, function() snap.arrow(direction) end, nil, "Windows|" .. about[direction])
    end

    add("SUPER + T", shell("event>>taskbar.focus"), nil, "Taskbar|Through the programs of the taskbar")
    add("SUPER + B", shell("event>>taskbar.tray"), nil, "Taskbar|To the icons beside the clock")
    for i = 1, 10 do
        add("SUPER + " .. i % 10, function()
            if tools.numbers() == "desktops" then
                desktops.focus(i)
            else
                hl.dispatch(shell("event>>taskbar.open " .. i))
            end
        end, nil, "Taskbar|Program " .. i .. " of the taskbar, or desktop " .. i)
        add("SUPER + SHIFT + " .. i % 10, function()
            if tools.numbers() == "desktops" then
                desktops.move(i)
            end
        end)
    end
    return keys
end

return M
