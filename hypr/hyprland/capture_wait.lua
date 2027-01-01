-- SPDX-License-Identifier: GPL-3.0-or-later
-- While a screenshot waits for its seconds (services/capture.qml) Escape ends the wait and nothing else has changed.
-- The key comes back by itself, also when the shell that asked for it is gone.
-- New: looked at a layer that takes the keyboard; Hyprland closes an open menu for it, and the menu is what the picture is for.

local M = {}

local SPARE_MS = 2000

local key
local limit = require("utils.countdown")()

function M.drop()
    if key then key:remove() end
    key = nil
    limit.stop()
end

function M.hold(seconds)
    M.drop()
    key = hl.bind("Escape", hl.dsp.event("muda-shell>>capture>>stop-waiting"), { description = "muda: Escape ends the wait for a screenshot" })
    limit.start(seconds * 1000 + SPARE_MS, M.drop)
end

return M
