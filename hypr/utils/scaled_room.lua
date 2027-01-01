-- SPDX-License-Identifier: GPL-3.0-or-later
-- A loose window on a screen whose scale or resolution changes: whole in sight, and as it was when the room is back.
-- New: looked at guests.lua (the same for a screen that was unplugged) and zones.lua

local windows = require("utils.windows")

local A_MOVE = 2

local M = {}

function M.seen_from(r, x, y)
    return windows.rect(r.x - x, r.y - y, r.w, r.h)
end

local function was_whole(r, room)
    return r.x >= 0 and r.y >= 0 and r.x + r.w <= room.w and r.y + r.h <= room.h
end

--- before: { w, h, held } of the last look. Returns where it belongs, or nil, and what to hold for the next look
function M.place(rect, before, screen, area, fit, grew)
    local here = M.seen_from(rect, screen.x, screen.y)
    local held = before.held
    local resized = before.w ~= screen.w or before.h ~= screen.h
    if held and not windows.near(here, held.put, A_MOVE) then
        held = grew(held.put, here) and { wanted = held.wanted, put = here } or nil
    end
    if not resized then return held and rect, held end
    if not held and not was_whole(here, before) then return nil end
    local wanted = held and held.wanted or here
    local there = M.seen_from(wanted, -screen.x, -screen.y)
    local to = fit(there, area)
    return to, not windows.near(to, there, 0) and { wanted = wanted, put = M.seen_from(to, screen.x, screen.y) } or nil
end

return M
