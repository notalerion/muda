-- SPDX-License-Identifier: GPL-3.0-or-later
-- Tells the shell of a window whose program had ended before it (shell/profiles/services/Fallen.qml). One that was closed
-- goes while its program still has memory: https://man7.org/linux/man-pages/man5/proc_pid_statm.5.html
-- New: looked at ANRManager.cpp of Hyprland, which only sees programs that hang.

local files = require("utils.files")

local function has_ended(pid)
    local pages = files.text("/proc/" .. pid .. "/statm")
    return pages == nil or pages:match("^0 ") ~= nil
end

hl.on("window.close", function(win)
    local pid = math.tointeger(win.pid) or 0
    if pid > 0 and has_ended(pid) then
        hl.dispatch(hl.dsp.event("muda-shell>>fell>>" .. pid .. "," .. (win.class or ""):gsub("%c", "")))
    end
end)
