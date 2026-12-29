-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Puts windows that are opened again where they were (shell/profiles/services/openagain.py starts
-- the programs). Loaded only when it is asked; two minutes later it forgets who did not come.
local json     = require("utils.json")
local desktops = require("hyprland.desktops")

local M = {}
local waiting, forget, listening = {}, nil, false

local function screen_of(want)
    local all = hl.get_monitors() or {}
    for _, field in ipairs({ "description", "name" }) do
        for _, mon in ipairs(all) do
            if mon[field] and mon[field] ~= "" and (mon[field] == want.screen or mon[field] == want.output) then return mon end
        end
    end
    return hl.get_active_monitor() or all[1]
end

local function address(win) return "address:" .. tostring(win.address) end

local function place(win, want)
    local mon = want.mon
    if not mon then return end
    if want.id then desktops.move_id(address(win), want.id) end
    if want.floating ~= win.floating then
        hl.dispatch(hl.dsp.window.float({ action = want.floating and "on" or "off", window = win }))
    end
    if want.floating and (want.full or 0) == 0 then
        -- Another size of the screen: the same part of it
        local scale = mon.scale or 1
        local w, h = mon.width / scale, mon.height / scale
        if (mon.transform or 0) % 2 == 1 then w, h = h, w end
        local fx = (want.screenW or 0) > 0 and w / want.screenW or 1
        local fy = (want.screenH or 0) > 0 and h / want.screenH or 1
        local x  = mon.x or mon.position and mon.position.x or 0
        local y  = mon.y or mon.position and mon.position.y or 0
        hl.dispatch(hl.dsp.window.resize({ x = math.floor(want.w * fx), y = math.floor(want.h * fy), relative = false, window = win }))
        hl.dispatch(hl.dsp.window.move({ x = math.floor(x + want.x * fx), y = math.floor(y + want.y * fy), relative = false, window = win }))
    end
    if (want.full or 0) == 1 then
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = win }))
    end
end

local function take(win)
    local class, best = win.initial_class or win.class, nil
    for i, want in ipairs(waiting) do
        if want.class == class or want.class == win.class then
            if want.title == win.title then best = i break end
            best = best or i
        end
    end
    if best then
        local want = table.remove(waiting, best)
        local ok, trouble = pcall(place, win, want)
        if not ok then print("[muda reopen] " .. tostring(trouble)) end
    end
    return best ~= nil
end

--- path: { take, windows }. With take, windows that are open already are put in place at once
function M.expect(path)
    local file = io.open(path)
    if not file then return end
    local ok, data = pcall(json.decode, file:read("a"))
    file:close()
    if not ok or type(data) ~= "table" then return end
    waiting = data.windows or {}

    -- Desktop 3 comes back as desktop 3: the ids are given out before the first window is there
    local counts, monitors = {}, {}
    for _, want in ipairs(waiting) do
        want.mon = screen_of(want)
        local name = want.mon and want.mon.name
        if name then
            counts[name] = math.max(counts[name] or 1, tonumber(want.desktop) or 1)
            monitors[name] = want.mon
        end
    end
    local ids = {}
    for name, count in pairs(counts) do ids[name] = desktops.reserve(monitors[name], math.min(count, 20)) end
    for _, want in ipairs(waiting) do
        want.id = want.mon and ids[want.mon.name][tonumber(want.desktop) or 1]
    end

    if data.take then
        for _, win in ipairs(hl.get_windows() or {}) do take(win) end
    end
    if not listening then
        listening = true
        hl.on("window.open", function(win)
            if win and #waiting > 0 then take(win) end
        end)
    end
    if forget then pcall(function() forget:set_enabled(false) end) end
    forget = hl.timer(function() waiting = {} end, { timeout = 120000, type = "oneshot" })
end

return M
