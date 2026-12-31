-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- The main screen on the side of the compositor: first focus after login, programs without a
-- place of their own, X11 programs. And where a window opens: on the screen where its program was
-- closed, at the place that hyprland/floating.lua gives it there.
--
-- Settings > Display writes STATE/caelestia/displays.json (shell/profiles/services/displays.qml,
-- which has the same rule for the main screen).

local json = require("utils.json")
local snap = require("hyprland.snap")
local floating = require("hyprland.floating")

local M      = {}
local kept   = {}
local closed = {}    -- class -> name of the screen its last window was closed on
local active = false -- a window had the focus before the newest one opened

local function state_dir()
    if MUDA_STATE_HOME then return MUDA_STATE_HOME end -- tools/live: that shell keeps its own
    local base = os.getenv("XDG_STATE_HOME")
    return base and base ~= "" and base or (os.getenv("HOME") or "") .. "/.local/state"
end
local closed_path = state_dir() .. "/muda/window-screens.json"
local told -- the main screen at the last read
local style_holds = true

local function read_json(path)
    local file = io.open(path, "r")
    if not file then return {} end
    local ok, data = pcall(json.decode, file:read("a"))
    file:close()
    return ok and type(data) == "table" and data or {}
end

local function screens()
    local out = {}
    for _, mon in ipairs(hl.get_monitors() or {}) do
        if mon.name ~= "FALLBACK" and mon.enabled ~= false and not mon.is_mirror then out[#out + 1] = mon end
    end
    return out
end

local function is_panel(name)
    return name:match("^eDP") or name:match("^LVDS") or name:match("^DSI")
end

local function option(key)
    local options = type(kept.options) == "table" and kept.options or {}
    return options[key] ~= false
end

-- The shell may put a checksum behind the description; here the description is enough
local function plain_key(key)
    return (tostring(key):gsub("#%x+$", ""):gsub("#%x+@", "@"))
end

local function plain_set(key)
    local out = {}
    for part in (key .. " + "):gmatch("(.-) %+ ") do out[#out + 1] = plain_key(part) end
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
    local keys, by_key = {}, {}
    for _, mon in ipairs(all) do
        local text = mon.description or ""
        local key  = text == "" and mon.name or "desc:" .. text .. (count[text] > 1 and "@" .. mon.name or "")
        keys[#keys + 1], by_key[key], by_key[mon.name] = key, mon, mon
    end
    table.sort(keys)
    local together, set = table.concat(keys, " + "), nil
    for key, value in pairs(type(kept.sets) == "table" and kept.sets or {}) do
        if type(value) == "table" and value.main and plain_set(key) == together then set = value end
    end
    local mon = set and by_key[plain_key(set.main)] or kept.main and by_key[plain_key(kept.main)]
    if mon then return mon end

    local best, score
    for _, each in ipairs(all) do
        local r     = snap.monitor_rect(each)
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
    kept = read_json(state_dir() .. "/caelestia/displays.json")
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
    local file = io.open(closed_path .. ".tmp", "w")
    if not file then return end
    file:write(json.encode({ version = 1, screens = closed }))
    file:close()
    os.rename(closed_path .. ".tmp", closed_path)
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

local function inside(r, x, y)
    return r and x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h
end

function M.stands(win, rect)
    return inside(snap.monitor_rect(win.monitor), rect.x + rect.w / 2, rect.y + rect.h / 2)
        or not style_holds and snap.may_stay(rect, snap.titlebar_inset_for(win), win.monitor)
end

local function fit(win)
    local mon = win.monitor
    if not win.floating or not mon or mon.name == "FALLBACK" or win.mapped == false or (tonumber(win.fullscreen) or 0) ~= 0
        or win.workspace and win.workspace.special then
        return
    end
    local bar   = snap.titlebar_inset_for(win)
    local rect  = { x = win.at.x, y = win.at.y, w = win.size.x, h = win.size.y }
    local moved = last[win.address] and last[win.address] ~= mon.name
    last[win.address] = mon.name
    if M.stands(win, rect) then
        if not moved then return end
        -- Dragged here: it stays under the hand
        local hand = hl.get_cursor_pos()
        if hand and inside({ x = rect.x, y = rect.y - bar, w = rect.w, h = rect.h + bar }, hand.x, hand.y) then return end
    end
    local to = floating.fit_single_screen(rect, snap.usable_area(mon, 0, bar))
    if not to then return end
    if math.abs(to.w - rect.w) > 1 or math.abs(to.h - rect.h) > 1 then
        hl.dispatch(hl.dsp.window.resize({ window = win, x = to.w, y = to.h, relative = false }))
    end
    if math.abs(to.x - rect.x) > 1 or math.abs(to.y - rect.y) > 1 then
        hl.dispatch(hl.dsp.window.move({ window = win, x = to.x, y = to.y, relative = false }))
    end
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
        local plain = plain_key(key):gsub("@[%w-]+$", "")
        if plain == mon.name or plain == "desc:" .. mon.description then return true end
    end
end

local DPI_AT_100 = 112
local ASPECT_NOT_SIZE_MM = 160

function M.scale_for(width, height, mm)
    if mm <= ASPECT_NOT_SIZE_MM then return 1 end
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
    local saved = read_json(closed_path)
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
    look()
    hl.on("hyprland.start", function()
        local mon = M.main()
        if mon then hl.dispatch(hl.dsp.focus({ monitor = mon.name })) end
        tell_x11()
    end)
end

return M
