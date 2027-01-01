-- SPDX-License-Identifier: GPL-3.0-or-later
-- The fields of a screen where windows snap: where each one lies, which go together, where Super and an arrow leads,
-- and the sums about screens. Asks nothing of Hyprland.
-- From: Mouse-First (src/js/geometry.js, MIT) for follow_edge; the layouts are those of Windows 11.

local windows = require("utils.windows")

local M = {}

local HALVES, THIRDS, UNEVEN, MIDDLE = { 1, 1 }, { 1, 1, 1 }, { 65, 35 }, { 1, 2, 1 }

local ZONES = {
    maximize            = {},
    left                = { across = { HALVES, 1 } },
    right               = { across = { HALVES, 2 } },
    top                 = { down = { HALVES, 1 } },
    bottom              = { down = { HALVES, 2 } },
    ["top-left"]        = { across = { HALVES, 1 }, down = { HALVES, 1 } },
    ["top-right"]       = { across = { HALVES, 2 }, down = { HALVES, 1 } },
    ["bottom-left"]     = { across = { HALVES, 1 }, down = { HALVES, 2 } },
    ["bottom-right"]    = { across = { HALVES, 2 }, down = { HALVES, 2 } },
    ["left-65"]         = { across = { UNEVEN, 1 } },
    ["right-35"]        = { across = { UNEVEN, 2 } },
    ["top-65"]          = { down = { UNEVEN, 1 } },
    ["bottom-35"]       = { down = { UNEVEN, 2 } },
    ["third-left"]      = { across = { THIRDS, 1 } },
    ["third-center"]    = { across = { THIRDS, 2 } },
    ["third-right"]     = { across = { THIRDS, 3 } },
    ["vthird-top"]      = { down = { THIRDS, 1 } },
    ["vthird-middle"]   = { down = { THIRDS, 2 } },
    ["vthird-bottom"]   = { down = { THIRDS, 3 } },
    ["quarter-25-left"]  = { across = { MIDDLE, 1 } },
    ["center-50"]        = { across = { MIDDLE, 2 } },
    ["quarter-25-right"] = { across = { MIDDLE, 3 } },
}

local LAYOUTS = {
    { "left", "right" },
    { "top", "bottom" },
    { "left-65", "right-35" },
    { "top-65", "bottom-35" },
    { "third-left", "third-center", "third-right" },
    { "vthird-top", "vthird-middle", "vthird-bottom" },
    { "quarter-25-left", "center-50", "quarter-25-right" },
    { "top-left", "top-right", "bottom-left", "bottom-right" },
    { "left", "top-right", "bottom-right" },
    { "right", "top-left", "bottom-left" },
    { "top", "bottom-left", "bottom-right" },
    { "bottom", "top-left", "top-right" },
}

M.STEPS = {
    left = {
        left = "beside", ["top-left"] = "beside", ["bottom-left"] = "beside",
        right = "restore", ["top-right"] = "top-left", ["bottom-right"] = "bottom-left", other = "left",
    },
    right = {
        right = "beside", ["top-right"] = "beside", ["bottom-right"] = "beside",
        left = "restore", ["top-left"] = "top-right", ["bottom-left"] = "bottom-right", other = "right",
    },
    up = {
        maximize = "stay", left = "top-left", right = "top-right", ["bottom-left"] = "left", ["bottom-right"] = "right",
        bottom = "restore", other = "maximize",
    },
    down = {
        maximize = "restore", ["top-left"] = "left", ["top-right"] = "right", left = "bottom-left", right = "bottom-right",
        top = "restore", other = "minimize",
    },
}
M.OPPOSITE = { left = "right", right = "left" }

local EDGE_REACH = 12
local LEAST_W, LEAST_H = 160, 120
local LIES_UNDER = 0.25
local CLEARLY_MORE = 1.02
local MIN_W, MIN_H = 320, 240
local RESTORE_W, RESTORE_H = 0.6, 0.65
local CURSOR_EDGE, CURSOR_CORNER = 1, 48
local OWN_TITLE_ROW, TITLEBAR_BUTTONS = 48, 138

local clamp, round = windows.clamp, windows.round

M.OWN_TITLE_ROW, M.TITLEBAR_BUTTONS = OWN_TITLE_ROW, TITLEBAR_BUTTONS

local function part(from, length, gap, split)
    if not split then
        return from, length
    end
    local weights, wanted = split[1], split[2]
    local heavy = 0
    for _, weight in ipairs(weights) do
        heavy = heavy + weight
    end
    local left = length - gap * (#weights - 1)
    for i, weight in ipairs(weights) do
        local size = windows.round(left * weight / heavy)
        if i == wanted then
            return from, size
        end
        from, left, heavy = from + size + gap, left - size, heavy - weight
    end
end

function M.rect(zone, area, gap)
    local at = ZONES[zone]
    if not at then
        return nil
    end
    local x, w = part(area.x, area.w, gap, at.across)
    local y, h = part(area.y, area.h, gap + (area.title_bar or 0), at.down)
    return windows.rect(x, y, w, h)
end

function M.covered(r, rects)
    local most = 0
    for _, by in ipairs(rects) do
        local w = math.min(r.x + r.w, by.x + by.w) - math.max(r.x, by.x)
        local h = math.min(r.y + r.h, by.y + by.h) - math.max(r.y, by.y)
        most = math.max(most, math.max(0, w) * math.max(0, h) / (r.w * r.h))
    end
    return most
end

function M.free_beside(zone, area, gap, taken)
    local best, room = nil, 0
    for _, layout in ipairs(LAYOUTS) do
        local first, size, has = nil, 0, false
        for _, each in ipairs(layout) do
            local r = M.rect(each, area, gap)
            has = has or each == zone
            if each ~= zone and M.covered(r, taken) <= LIES_UNDER then
                first, size = first or each, size + r.w * r.h
            end
        end
        if has and size > room * CLEARLY_MORE then
            best, room = first, size
        end
    end
    return best
end

function M.carried(zone, from, target, area, gap)
    local was, now = M.rect(zone, from, gap), M.rect(zone, area, gap)
    local x, y = now.x + target.x - was.x, now.y + target.y - was.y
    local left, top = math.max(x, area.x), math.max(y, area.y)
    local w = math.min(x + now.w + target.w - was.w, area.x + area.w) - left
    local h = math.min(y + now.h + target.h - was.h, area.y + area.h) - top
    return w >= MIN_W and h >= MIN_H and windows.rect(left, top, w, h) or now
end

function M.follow_edge(before, after, other, gap)
    local r = { x = other.x, y = other.y, w = other.w, h = other.h }
    local changed = false
    local function follow(at, size, cross, cross_size)
        if other[cross] >= before[cross] + before[cross_size] or other[cross] + other[cross_size] <= before[cross] then
            return
        end
        local was_end, is_end = before[at] + before[size], after[at] + after[size]
        if math.abs(other[at] - was_end - gap) <= EDGE_REACH and is_end ~= was_end then
            r[at] = is_end + gap
            r[size] = other[at] + other[size] - r[at]
            changed = true
        end
        if math.abs(other[at] + other[size] + gap - before[at]) <= EDGE_REACH and after[at] ~= before[at] then
            r[size] = after[at] - gap - other[at]
            changed = true
        end
    end
    follow("x", "w", "y", "h")
    follow("y", "h", "x", "w")
    return changed and r.w >= LEAST_W and r.h >= LEAST_H and windows.rect(r.x, r.y, r.w, r.h) or nil
end

function M.area(screen, gap, title_bar)
    local taken = screen.reserved
    local area = windows.rect(
        screen.x + taken.left + gap,
        screen.y + taken.top + gap + title_bar,
        screen.w - taken.left - taken.right - 2 * gap,
        screen.h - taken.top - taken.bottom - 2 * gap - title_bar
    )
    area.title_bar = title_bar
    return area
end

function M.screen_at(screens, x, y)
    local best, least = nil, math.huge
    for _, screen in ipairs(screens) do
        if windows.contains(screen, x, y) then
            return screen
        end
        local dx = math.max(screen.x - x, 0, x - (screen.x + screen.w))
        local dy = math.max(screen.y - y, 0, y - (screen.y + screen.h))
        local far = dx * dx + dy * dy
        if far < least then
            best, least = screen, far
        end
    end
    return best
end

function M.screen_beside(screen, side, screens, x, y)
    x, y = x or screen.x + screen.w / 2, y or screen.y + screen.h / 2
    x = side == "left" and screen.x - 1 or side == "right" and screen.x + screen.w + 1 or x
    y = side == "top" and screen.y - 1 or y
    for _, other in ipairs(screens) do
        if other.name ~= screen.name and windows.contains(other, x, y) then
            return other
        end
    end
    return nil
end

function M.at_edge(screen, cursor, screens, with_top)
    local function at(side, touches)
        return touches and not M.screen_beside(screen, side, screens, cursor.x, cursor.y)
    end
    local side = at("left", cursor.x <= screen.x + CURSOR_EDGE) and "left"
        or at("right", cursor.x >= screen.x + screen.w - 1 - CURSOR_EDGE) and "right"
    if side then
        if cursor.y <= screen.y + screen.reserved.top + CURSOR_CORNER then
            return "top-" .. side
        elseif cursor.y >= screen.y + screen.h - screen.reserved.bottom - CURSOR_CORNER then
            return "bottom-" .. side
        end
        return side
    end
    return with_top and at("top", cursor.y <= screen.y + CURSOR_EDGE) and "maximize" or nil
end

function M.may_stay(r, bar, mon, screens)
    local nearest = M.screen_at(screens, r.x + r.w / 2, r.y + r.h / 2)
    if not nearest or not mon or nearest.name ~= mon.name then
        return false
    end
    for _, screen in ipairs(screens) do
        if r.x < screen.x + screen.w and r.x + r.w > screen.x
            and r.y - bar < screen.y + screen.h and r.y - bar + OWN_TITLE_ROW > screen.y then
            return true
        end
    end
    return false
end

function M.title_in_reach(r, bar, screen, usual_bar)
    local area, taken = M.area(screen, 0, 0), screen.reserved
    local row = bar > 0 and bar or usual_bar
    local lower_edge_in_sight = area.y + area.h - r.h - bar
    local top = clamp(r.y - bar, math.min(area.y, lower_edge_in_sight), area.y + area.h - row)
    local min_x = taken.left > 0 and area.x + TITLEBAR_BUTTONS + OWN_TITLE_ROW - r.w or -math.huge
    local max_x = taken.right > 0 and area.x + area.w - OWN_TITLE_ROW or math.huge
    return windows.rect(clamp(r.x, min_x, max_x), top + bar, r.w, r.h)
end

function M.default_size(area)
    return { w = round(area.w * RESTORE_W), h = round(area.h * RESTORE_H) }
end

function M.restore_size(remembered, area)
    local size = remembered or M.default_size(area)
    return round(clamp(size.w, math.min(MIN_W, area.w), area.w)), round(clamp(size.h, math.min(MIN_H, area.h), area.h))
end

return M
