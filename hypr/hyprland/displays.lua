-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- The main screen on the side of the compositor: first focus after login, programs without a
-- place of their own, X11 programs. And where a window opens: on the screen where its program was
-- closed, at the place that hyprland/floating.lua gives it there.
--
-- Settings > Display writes STATE/caelestia/displays.json (shell/profiles/services/displays.qml,
-- which has the same rule for the main screen). A screen nobody has set gets its resolution, rate
-- and scale here (set_up); the shell only asks what it is for and puts it beside the main one.

local files = require("utils.files")
local windows = require("utils.windows")
local keys = require("utils.screens")
local snap = require("hyprland.snap")
local floating = require("hyprland.floating")

local screens = windows.monitors

local M      = {}
local kept   = {}
local closed = {}    -- class -> name of the screen its last window was closed on
local active = false -- a window had the focus before the newest one opened

local closed_path = files.lasting("window-screens.json")
local told -- the main screen at the last read
local style_holds = true

local function is_panel(name)
    return name:match("^eDP") or name:match("^LVDS") or name:match("^DSI")
end

local function option(key)
    local options = type(kept.options) == "table" and kept.options or {}
    return options[key] ~= false
end

local function plain_set(key)
    local out = {}
    for part in (key .. " + "):gmatch("(.-) %+ ") do out[#out + 1] = keys.without_sum(part) end
    table.sort(out)
    return table.concat(out, " + ")
end

--- The main screen: chosen for these screens, chosen at all, laptop panel, largest not upright, at 0,0
function M.main()
    local all, count = screens(), {}
    for _, mon in ipairs(all) do
        local text = mon.description or ""
        count[text] = (count[text] or 0) + 1
    end
    local names, by_key = {}, {}
    for _, mon in ipairs(all) do
        local text = mon.description or ""
        local key  = text == "" and mon.name or "desc:" .. text .. (count[text] > 1 and "@" .. mon.name or "")
        names[#names + 1], by_key[key], by_key[mon.name] = key, mon, mon
    end
    table.sort(names)
    local together, set = table.concat(names, " + "), nil
    for key, value in pairs(type(kept.sets) == "table" and kept.sets or {}) do
        if type(value) == "table" and value.main and plain_set(key) == together then set = value end
    end
    local mon = set and by_key[keys.without_sum(set.main)] or kept.main and by_key[keys.without_sum(kept.main)]
    if mon then return mon end

    local best, score
    for _, each in ipairs(all) do
        local r     = windows.screen(each)
        local zero  = r and r.x == 0 and r.y == 0 and 1 or 0
        local value = is_panel(each.name) and math.huge
            or r and r.w >= r.h and each.width * each.height + zero
            or zero - 1
        if not best or value > score then best, score = each, value end
    end
    return best
end

-- XWayland tells games which screen is the first one. Asking starts it, so not with a single screen
local function tell_x11()
    local mon = M.main()
    if mon and #screens() > 1 and mon.name:match("^[%w._-]+$") then
        hl.exec_cmd("command -v xrandr >/dev/null && xrandr --output " .. mon.name .. " --primary")
    end
end

-- Hyprland's own snapping holds a dragged window at the edge of its screen until it is pulled further
local function apply_hold()
    local on = style_holds
    if type(kept.options) == "table" and type(kept.options.hold) == "boolean" then on = kept.options.hold end
    hl.config({ general = { snap = { enabled = on, monitor_gap = 32, window_gap = 0 } } })
end

function M.hold_unless_chosen(on)
    style_holds = on
    apply_hold()
end

local function tell_main()
    local mon = M.main()
    if mon then hl.config({ cursor = { default_monitor = mon.name } }) end
    tell_x11()
    return mon
end

--- What Settings > Display wrote
function M.read()
    kept = files.read(files.state("caelestia/displays.json"))
    apply_hold()
    local mon = tell_main()
    -- "Only the main screen changes" (desktops.lua) goes by it
    local name = mon and mon.name
    if told and name ~= told then
        local ok, desktops = pcall(require, "hyprland.desktops")
        if ok then desktops.start() end
    end
    told = name
end

local function by_name(name)
    for _, mon in ipairs(screens()) do
        if mon.name == name then return mon end
    end
end

local SHELL = "org.quickshell"

local function plain(win)
    return win and win.class and win.class ~= "" and win.class:lower() ~= SHELL and win.monitor
        and not win.pinned and not (win.workspace and win.workspace.special)
end

local function sibling(win)
    for _, other in ipairs(hl.get_windows() or {}) do
        if other.address ~= win.address and other.class == win.class and other.mapped ~= false then return true end
    end
end

local function opened(win)
    local before = active
    active = true
    -- Dialogs and second windows stay where the program is
    if plain(win) and #screens() > 1 and not sibling(win) then
        local want = option("remember") and closed[win.class:lower()]
        local mon  = want and by_name(want) or not before and M.main() or nil
        if mon and mon.name ~= win.monitor.name then
            hl.dispatch(hl.dsp.window.move({ window = win, monitor = mon.name, follow = true }))
        end
    end
    floating.place_new_window(win)
end

local writing
local function write_closed()
    if not writing then return end
    writing = nil
    files.write(closed_path, { version = 1, screens = closed })
end

local function closing(win)
    if not plain(win) or sibling(win) then return end
    local class = win.class:lower()
    if closed[class] == win.monitor.name then return end
    closed[class] = win.monitor.name
    -- Not in the frame in which the window goes: the disk may let the compositor wait
    writing = writing or hl.timer(write_closed, { timeout = 1000, type = "oneshot" })
end

-- ── No window between the screens ─────────────────────────────
-- Hyprland draws a window only on the screen of its desktop. One that stands elsewhere is on no
-- screen at all, so the centre of a floating window always lies on the screen of its desktop.
-- While dragging, Hyprland itself gives the window to the desktop under it.

local last = {} -- address -> screen at the last look

function M.stands(win, rect)
    local screen = windows.screen(win.monitor)
    return screen and windows.contains(screen, rect.x + rect.w / 2, rect.y + rect.h / 2)
        or not style_holds and snap.may_stay(rect, snap.titlebar_inset_for(win), win.monitor)
end

local function fit(win)
    local mon = win.monitor
    if not win.floating or not mon or mon.name == "FALLBACK" or win.mapped == false or windows.fullscreen(win) ~= 0
        or win.workspace and win.workspace.special then
        return
    end
    local bar   = snap.titlebar_inset_for(win)
    local rect  = windows.rect_of(win)
    local moved = last[win.address] and last[win.address] ~= mon.name
    last[win.address] = mon.name
    if M.stands(win, rect) then
        if not moved then return end
        -- Dragged here: it stays under the hand
        local hand = hl.get_cursor_pos()
        if hand and windows.contains({ x = rect.x, y = rect.y - bar, w = rect.w, h = rect.h + bar }, hand.x, hand.y) then return end
    end
    local to = floating.fit_single_screen(rect, snap.usable_area(mon, 0, bar))
    if to and not windows.near(to, rect, 1) then windows.put(win, to) end
end

local net

function M.trial(seconds, back)
    if net then net:set_enabled(false) end
    net = seconds and hl.timer(function()
        net = nil
        back()
    end, { timeout = seconds * 1000, type = "oneshot" }) or nil
end

function M.gather()
    snap.follow_room()
    local here = {}
    for _, win in ipairs(hl.get_windows() or {}) do
        here[win.address] = true
        fit(win)
    end
    for address in pairs(last) do
        if not here[address] then last[address] = nil end
    end
end

-- Hyprland tells of a window that goes to another desktop before it has moved, and of nothing after:
-- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/desktop/view/window/Window.cpp#L482
local looking
local function look()
    if looking then return end
    looking = hl.timer(function()
        looking = nil
        M.gather()
    end, { timeout = 1, type = "oneshot" })
end

-- New: highrr takes a small picture if it is faster, highres one the panel only shrinks, https://wiki.hypr.land/Configuring/Monitors/
local outputs_of_user = {}

local function set_by_user(mon)
    for _, output in ipairs(outputs_of_user) do
        local text = output:match("^desc:(.*)")
        if output == "" or output == mon.name or text and mon.description:sub(1, #text) == text then return true end
    end
    for key in pairs(type(kept.screens) == "table" and kept.screens or {}) do
        local screen = keys.parts(key).screen
        if screen == mon.name or screen == "desc:" .. mon.description then return true end
    end
end

local DPI_AT_100 = 112
local ASPECT_NOT_SIZE_MM = 160
local WIDTH_4K, SCALE_4K_WITHOUT_SIZE = 3840, 1.5

function M.scale_for(width, height, mm)
    if mm <= ASPECT_NOT_SIZE_MM then return width >= WIDTH_4K and SCALE_4K_WITHOUT_SIZE or 1 end
    local want, best = math.floor(width * 25.4 / mm / DPI_AT_100 * 4 + 0.5) * 30, 120
    for n = 120, 480 do
        if width * 120 % n == 0 and height * 120 % n == 0 and math.abs(n - want) < math.abs(best - want) then best = n end
    end
    return best / 120
end

function M.best_mode(modes)
    local best
    for _, mode in ipairs(modes) do
        if mode.preferred then best = best or mode end
    end
    for _, mode in ipairs(best and modes or {}) do
        if mode.width == best.width and mode.height == best.height and mode.refresh_rate > best.refresh_rate then best = mode end
    end
    return best
end

local function set_up(mon)
    local mode = M.best_mode(mon.available_modes)
    if not mode or mon.name == "FALLBACK" or mon.is_mirror or set_by_user(mon) then return end
    hl.monitor({
        output   = mon.name,
        mode     = string.format("%dx%d@%.3f", mode.width, mode.height, mode.refresh_rate),
        position = "auto",
        scale    = M.scale_for(mode.width, mode.height, mon.physical_width),
    })
end

function M.set_up_all(outputs)
    outputs_of_user = outputs
    for _, mon in ipairs(screens()) do set_up(mon) end
end

-- Xwayland learns of a screen after Hyprland's event and tells nobody when it has: xrandr has to wait for it
local pending
local function changed()
    if pending then pending:set_enabled(false) end
    pending = hl.timer(function()
        pending = nil
        tell_main()
    end, { timeout = 600, type = "oneshot" })
end

function M.start()
    local saved = files.read(closed_path)
    if saved.version == 1 and type(saved.screens) == "table" then closed = saved.screens end
    active = hl.get_active_window() ~= nil
    M.read()
    hl.on("window.open", opened)
    hl.on("window.close", closing)
    hl.on("config.unload", write_closed)
    hl.on("window.active", function(win) active = win ~= nil end)
    for _, event in ipairs({ "window.open", "window.active", "window.fullscreen", "window.move_to_workspace",
        "workspace.move_to_monitor", "monitor.focused", "layer.opened" }) do
        hl.on(event, look)
    end
    hl.on("monitor.added", set_up)
    hl.on("monitor.added", changed)
    hl.on("monitor.removed", changed)
    hl.on("monitor.layout_changed", changed)
    hl.on("monitor.layout_changed", function() hl.dispatch(hl.dsp.event("muda-screens")) end)
    look()
    hl.on("hyprland.start", function()
        local mon = M.main()
        if mon then hl.dispatch(hl.dsp.focus({ monitor = mon.name })) end
        tell_x11()
    end)
end

return M
