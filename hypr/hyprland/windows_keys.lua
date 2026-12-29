-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Keys of Windows 11, for the windows style (profiles/windows.lua) and for a running foreign
-- session (tools/live/keys.lua). The shell is asked through Hyprland's event socket, at once;
-- `qs ipc` starts a program for every key and takes over a second when the machine is busy.
-- Win, Win+E, N, L, Tab of groups and Ctrl+Shift+Esc are in keybinds.lua for all styles.

local repeating = { repeating = true }

--- List of { key, action, flags }
return function(snap, floating)
    local function shell(text)
        return hl.dsp.event("muda-shell>>" .. text)
    end

    local keys = {
        { "SUPER + A",           shell("toggle>>quickSettings") },
        { "SUPER + I",           hl.dsp.global("caelestia:nexus") },
        { "SUPER + S",           hl.dsp.global("caelestia:launcher") }, -- Search is the Start menu here
        { "SUPER + R",           shell("toggle>>run") },
        { "SUPER + V",           shell("toggle>>clipboard") },
        { "SUPER + Tab",         shell("toggle>>taskView") },
        { "SUPER + Z",           shell("toggle>>snap") },
        { "SUPER + SHIFT + S",   shell("toggle>>screenshot") },
        { "Print",               shell("toggle>>screenshot") },
        { "ALT + TAB",           shell("event>>altTab.next"), repeating },
        { "SHIFT + ALT + TAB",   shell("event>>altTab.prev"), repeating },
        { "ALT + ALT_L",         shell("event>>altTab.commit"), { release = true, non_consuming = true } },
        { "SUPER + D",           function() floating.show_desktop() end },
        { "SUPER + X", function()
            local monitor = hl.get_active_monitor()
            if monitor then
                hl.dispatch(shell("event>>start.menu " .. monitor.name))
            end
        end },
        { "ALT + F4", function()
            -- On the bare desktop Windows asks whether to shut down
            hl.dispatch(hl.get_active_window() and hl.dsp.window.close() or shell("toggle>>power"))
        end },
    }
    for _, direction in ipairs({ "left", "right", "up", "down" }) do
        keys[#keys + 1] = { "SUPER + " .. direction, function() snap.arrow(direction) end }
    end
    return keys
end
