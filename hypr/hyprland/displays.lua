-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- The main screen on the side of the compositor: first focus after login, programs without a
-- place of their own, X11 programs. And where a window opens: on the screen where its program was
-- closed, at the place that hyprland/floating.lua gives it there.
--
-- Settings > Display writes STATE/caelestia/displays.json (shell/profiles/services/displays.qml,
-- which has the same rule for the main screen). A screen nobody has set gets its resolution, rate
-- and scale here (set_up); the shell asks what it is for, puts it beside the main one, and asks on it
-- whether a faster rate offered here can be seen.

local files = require("utils.files")
local windows = require("utils.windows")
local keys = require("utils.screens")
local snap = require("hyprland.snap")
local floating = require("hyprland.floating")
local places = require("hyprland.program_places")
local typing = require("hyprland.typing")
local countdown = require("utils.countdown")
local scaled_room = require("utils.scaled_room")

local screens = windows.monitors

local M      = {}
local kept   = {}
local closed = {}    -- class -> name of the screen its last window was closed on
local active = false -- a window had the focus before the newest one opened

local closed_path = files.lasting("window-screens.json")
local rates_path  = files.lasting("screen-rates.json")
local told -- the main screen at the last read
local style_holds = true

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
        local value = keys.is_panel(each.name) and math.huge
            or r and r.w >= r.h and each.width * each.height + zero
            or zero - 1
        if not best or value > score then best, score = each, value end
    end
    return best
end

local x11_guard = 'pgrep -u "$(id -u)" -x Xwayland >/dev/null'
local x11_ready = false

-- XWayland tells games which screen is the first one
local function tell_x11()
    local mon = M.main()
    if mon and #screens() > 1 and mon.name:match("^[%w._-]+$") then
        hl.exec_cmd(x11_guard .. " && command -v xrandr >/dev/null && xrandr --output " .. mon.name .. " --primary")
    end
end

-- Hyprland's own snapping holds a dragged window at the edge of its screen until it is pulled further
local function apply_hold()
    local on = style_holds
    if type(kept.options) == "table" and type(kept.options.hold) == "boolean" then on = kept.options.hold end
    hl.config({ general = { snap = { enabled = on, monitor_gap = 32, window_gap = 0 } } })
end

local function apply_edges()
    local plugin = hl.plugin and hl.plugin.screen_edges
    if plugin then plugin.cross(option("crossEdges") and #screens() > 1) end
end

function M.hold_unless_chosen(on)
    style_holds = on
    apply_hold()
end

local DPI_OF_X11 = 96
local XRDB = "/usr/bin/xrdb"
local arrange_again
local dpi_path = files.session("muda-x11-dpi")
local told_dpi = tonumber(files.text(dpi_path) or "")
local is_sharp = false

-- X11 has one Xft.dpi for all screens, so the main one decides: https://wiki.hypr.land/configuring/extra/xwayland/
local function draw_x11(mon)
    local sharp = option("sharpX11") and mon.scale > 1 and files.exists(XRDB)
    if sharp ~= is_sharp then
        is_sharp = sharp
        hl.config({ xwayland = { force_zero_scaling = sharp } })
        arrange_again(mon)
    end
    local dpi = sharp and math.floor(DPI_OF_X11 * mon.scale + 0.5) or told_dpi and DPI_OF_X11
    if dpi and dpi ~= told_dpi then
        told_dpi = dpi
        files.put(dpi_path, tostring(dpi))
        hl.exec_cmd(string.format("%s && printf 'Xft.dpi: %d\\n' | %s -nocpp -merge", x11_guard, dpi, XRDB))
    end
end

local function tell_main()
    x11_ready = false
    local mon = M.main()
    if mon then
        hl.config({ cursor = { default_monitor = mon.name } })
        if mon.name ~= "FALLBACK" then draw_x11(mon) end
    end
    tell_x11()
    return mon
end

--- What Settings > Display wrote
function M.read()
    kept = files.read(files.state("caelestia/displays.json"))
    apply_hold()
    apply_edges()
    local mon = tell_main()
    -- "Only the main screen changes" (desktops.lua) goes by it
    local name = mon and mon.name
    if told and name ~= told then
        local ok, desktops = pcall(require, "hyprland.desktops")
        if ok then desktops.start() end
    end
    told = name
end

local SHELL = "org.quickshell"

local function plain(win)
    return win and win.class and win.class ~= "" and win.class:lower() ~= SHELL and win.monitor
        and not win.pinned and not windows.is_special(win)
end

local function sibling(win)
    for _, other in ipairs(hl.get_windows() or {}) do
        if other.address ~= win.address and other.class == win.class and other.mapped ~= false then return true end
    end
end

local function opened(win)
    if win and win.xwayland and not x11_ready then
        x11_ready = true
        local mon = M.main()
        if mon and #screens() > 1 and mon.name:match("^[%w._-]+$") then
            hl.exec_cmd("command -v xrandr >/dev/null && xrandr --output " .. mon.name .. " --primary")
        end
        if told_dpi and files.exists(XRDB) then
            hl.exec_cmd(string.format("printf 'Xft.dpi: %d\\n' | %s -nocpp -merge", told_dpi, XRDB))
        end
    end
    local before = active
    active = true
    -- Dialogs and second windows stay where the program is
    if plain(win) and #screens() > 1 and not sibling(win) and not places.decides(win) then
        local want = option("remember") and closed[win.class:lower()]
        local mon  = want and windows.monitor(want) or not before and M.main() or nil
        if mon and mon.name ~= win.monitor.name then
            hl.dispatch(hl.dsp.window.move({ window = win, monitor = mon.name, follow = not typing.waits(win) }))
        end
    end
    floating.place_new_window(win)
end

local writing = countdown()
local may_write_closed = true
local function write_closed()
    if may_write_closed then files.write(closed_path, { version = 1, screens = closed }) end
end

local function closing(win)
    if not plain(win) or sibling(win) then return end
    local class = win.class:lower()
    if closed[class] == win.monitor.name then return end
    closed[class] = win.monitor.name
    -- Not in the frame in which the window goes: the disk may let the compositor wait
    writing.start_once(1000, write_closed)
end

-- ── No window between the screens ─────────────────────────────
-- Hyprland draws a window only on the screen of its desktop. One that stands elsewhere is on no
-- screen at all, so the centre of a floating window always lies on the screen of its desktop.
-- While dragging, Hyprland itself gives the window to the desktop under it.

local last = {} -- address -> { monitor, w, h, held } at the last look

function M.stands(win, rect)
    local screen = windows.screen(win.monitor)
    return screen and windows.contains(screen, rect.x + rect.w / 2, rect.y + rect.h / 2)
        or not style_holds and snap.may_stay(rect, snap.titlebar_inset_for(win), win.monitor)
end

local function keeps_its_size(win)
    return snap.is_managed(win) or windows.has_tag(win, "game") or windows.has_tag(win, "xwl_popup")
end

local function fit(win)
    local mon = win.monitor
    if not windows.is_loose(win) or mon.name == "FALLBACK" then return end
    local rect = windows.rect_of(win)
    local screen, area = snap.room_of(win)
    if not screen then return end
    local before = last[win.address]
    local moved  = before and before.monitor ~= mon.name
    local now    = { monitor = mon.name, w = screen.w, h = screen.h }
    last[win.address] = now
    if before and not moved and not keeps_its_size(win) then
        local place, held = scaled_room.place(rect, before, screen, area, floating.fit_single_screen, floating.grew_back)
        now.held = held
        if place then
            if not windows.near(place, rect, 1) then
                floating.put_in_room(win, rect, place, function(r)
                    local latest = last[win.address]
                    if latest and latest.held then latest.held.put = scaled_room.seen_from(r, screen.x, screen.y) end
                end)
            end
            return
        end
    end
    if M.stands(win, rect) then
        if not moved then return end
        -- Dragged here: it stays under the hand
        local hand, bar = hl.get_cursor_pos(), area.title_bar
        if hand and windows.contains({ x = rect.x, y = rect.y - bar, w = rect.w, h = rect.h + bar }, hand.x, hand.y) then return end
    end
    local to = floating.fit_single_screen(rect, area)
    if to and not windows.near(to, rect, 1) then floating.put_in_room(win, rect, to) end
end

local owed_to_absent = {}
local trial = countdown()

--- A trial that nobody has answered goes back before the next one begins
function M.trial(seconds, back)
    if seconds then
        trial.now()
        trial.start(seconds * 1000, back)
    else
        trial.stop()
    end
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
local looking = countdown()
local function look()
    looking.start_once(1, M.gather)
end

-- New: highrr takes a small picture if it is faster, highres one the panel only shrinks, https://wiki.hypr.land/Configuring/Monitors/
local rules_of_user = {}
local outputs_in_order = {}
local fast_before_trials = {}

local function is_named(output, mon)
    local text = output:match("^desc:(.*)")
    return output == mon.name or text ~= nil and mon.description:sub(1, #text) == text
end

local function rules_for(mon)
    local out = {}
    for _, rule in ipairs(rules_of_user) do
        local output = rule.output or ""
        if output == "" or is_named(output, mon) then out[#out + 1] = rule end
    end
    return out
end

local function is_screen(key, mon)
    local screen = keys.parts(key).screen
    return screen == mon.name or screen == "desc:" .. mon.description
end

local function kept_for(mon)
    local open
    for key, screen in pairs(type(kept.screens) == "table" and kept.screens or {}) do
        if type(screen) == "table" and is_screen(key, mon) then
            if not screen.open then return screen end
            open = screen
        end
    end
    return open
end

local COLOUR_BY_HAND = { "bitdepth", "cm", "icc", "sdr_eotf", "sdrbrightness", "sdrsaturation", "supports_hdr", "supports_wide_color",
    "sdr_min_luminance", "sdr_max_luminance", "min_luminance", "max_luminance", "max_avg_luminance" }

local function by_hand(mon)
    local vrr, colour = false, false
    for _, own in ipairs(rules_for(mon)) do
        vrr = vrr or own.vrr ~= nil
        for _, name in ipairs(COLOUR_BY_HAND) do colour = colour or own[name] ~= nil end
    end
    return { vrr = vrr, colour = colour }
end

local given = {}

-- Two screens of one model differ only in the sum of their EDID, which only the shell knows
local function colour_kept(mon)
    local last = given[mon.name]
    if last and last.description == mon.description then return last.colour end
    local found, count = nil, 0
    for key, colour in pairs(type(kept.colour) == "table" and kept.colour or {}) do
        if is_screen(key, mon) then
            local connector = keys.parts(key).connector
            if connector == mon.name then return colour end
            if not connector then found, count = colour, count + 1 end
        end
    end
    return count == 1 and found or nil
end

local function colour_fields(mon, chosen)
    local fields, own = keys.colour(chosen or colour_kept(mon)), by_hand(mon)
    if own.colour then fields = { vrr = fields.vrr } end
    if own.vrr then fields.vrr = nil end
    return fields
end

local with_profile = {}
local vrr_waits = false

local function rule_in_force(mon)
    if with_profile[mon.name] ~= nil then return mon.name end
    for i = #outputs_in_order, 1, -1 do
        if is_named(outputs_in_order[i], mon) then return outputs_in_order[i] end
    end
end

-- Hyprland places the screens of X11 anew only after a rule that differs, not after force_zero_scaling:
-- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/shared/monitor/MonitorRuleManager.cpp#L178
local nudge = 0
function arrange_again(mon)
    local output = rule_in_force(mon)
    if not output or by_hand(mon).colour then return end
    nudge = nudge % 2 + 1
    hl.monitor({ output = output, min_luminance = keys.colour(colour_kept(mon)).min_luminance - 4 * nudge })
end

-- hl.monitor cannot take `icc` out of a rule, an empty one is an error: only a reload begins without it
-- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/shared/monitor/Parser.cpp#L277
local function give_rule(spec)
    if with_profile[spec.output] and not spec.icc then
        hl.exec_cmd("hyprctl reload")
        return
    end
    with_profile[spec.output] = spec.icc ~= nil
    vrr_waits = true
    hl.monitor(spec)
end

-- Hyprland looks at vrr before it has taken the new rule on, and not after:
-- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/supplementary/propRefresher/PropRefresher.cpp#L123
local function wake_vrr()
    if not vrr_waits then return end
    vrr_waits = false
    hl.config({ misc = { vrr = tonumber((hl.get_config("misc.vrr"))) or 0 } })
end

local function tell_by_hand(mon)
    local own = by_hand(mon)
    local usual = tonumber((hl.get_config("misc.vrr"))) or 0
    hl.dispatch(hl.dsp.event(string.format("muda-by-hand>>%s>>%s>>%s>>%d", mon.name, own.vrr, own.colour, usual)))
end

local function was_fast_before(mon)
    for _, key in ipairs(fast_before_trials) do
        if is_screen(key, mon) then return true end
    end
    return false
end

local function read_fast_before_trials()
    local saved, may_write = files.versioned(rates_path, 1)
    if type(saved.fast) == "table" then
        fast_before_trials = saved.fast
        return
    end
    local known = files.read(files.lasting("known.json")).screens
    for key in pairs(type(known) == "table" and known or {}) do
        fast_before_trials[#fast_before_trials + 1] = key
    end
    if may_write then files.write(rates_path, { version = 1, fast = fast_before_trials }) end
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

function M.usual_mode(modes)
    for _, mode in ipairs(modes) do
        if mode.preferred then return mode end
    end
end

function M.best_mode(modes)
    local best = M.usual_mode(modes)
    for _, mode in ipairs(best and modes or {}) do
        if mode.width == best.width and mode.height == best.height and mode.refresh_rate > best.refresh_rate then best = mode end
    end
    return best
end

local RATES_ALIKE_HZ = 1

local OFFERS_A_FASTER_RATE = false

local function mode_on_trial(mon)
    if not OFFERS_A_FASTER_RATE then return end
    local mode, usual = M.best_mode(mon.available_modes), M.usual_mode(mon.available_modes)
    if not mode or mode.refresh_rate <= usual.refresh_rate + RATES_ALIKE_HZ then return end
    if keys.is_panel(mon.name) or was_fast_before(mon) or #rules_for(mon) > 0 then return end
    local screen = kept_for(mon)
    if screen and not screen.open then return end
    return mode
end

local function offer(mon)
    if mon.name == "FALLBACK" or mon.is_mirror then return end
    tell_by_hand(mon)
    local mode = mode_on_trial(mon)
    if mode then hl.dispatch(hl.dsp.event(string.format("muda-rate>>%s>>%.3f", mon.name, mode.refresh_rate))) end
end

function M.offer_all()
    for _, mon in ipairs(screens()) do offer(mon) end
end

local rule_made_for = {}

local function follow_connector(mon)
    local former = rule_made_for[mon.name]
    if not former or is_screen(former, mon) then return end
    rule_made_for[mon.name] = nil
    local this = "desc:" .. mon.description
    local rule = keys.kept_rules({ [this] = kept_for(mon) })[1]
    if not rule then return end
    rule.output, rule.screen = mon.name, this
    M.set({ rule })
end

local function set_up(mon)
    if mon.name == "FALLBACK" or mon.is_mirror or #rules_for(mon) > 0 or kept_for(mon) then return end
    local mode = mode_on_trial(mon) and M.usual_mode(mon.available_modes) or M.best_mode(mon.available_modes)
    if not mode then return end
    rule_made_for[mon.name] = "desc:" .. mon.description
    local spec    = colour_fields(mon)
    spec.output   = mon.name
    spec.mode     = string.format("%dx%d@%.3f", mode.width, mode.height, mode.refresh_rate)
    spec.position = "auto"
    spec.scale    = M.scale_for(mode.width, mode.height, mon.physical_width)
    give_rule(spec)
end

function M.set_up_all(rules, outputs)
    rules_of_user, outputs_in_order = rules, outputs
    for _, mon in ipairs(screens()) do set_up(mon) end
end

local PLACE = { output = true, mode = true, position = true, scale = true, transform = true, disabled = true, mirror = true }

--- Rules as hl.monitor takes them. With `screen`, a key of displays.json: only while that screen hangs there.
--- `colour`, as an entry of `colour` there, counts in place of the kept one.
--- 10 bit, HDR and VRR from the user's own rules stay, also those for desc:... or for all screens
function M.set(rules)
    for _, rule in ipairs(rules) do
        local mon = windows.monitor(rule.output)
        if not rule.screen or mon and is_screen(rule.screen, mon) then
            local screen = mon or { name = rule.output, description = "" }
            if rule.colour and mon then given[mon.name] = { description = mon.description, colour = rule.colour } end
            local spec = colour_fields(screen, rule.colour)
            for _, own in ipairs(rules_for(screen)) do
                for key, value in pairs(own) do
                    if not PLACE[key] then spec[key] = value end
                end
            end
            for key, value in pairs(rule) do spec[key] = value end
            rule_made_for[rule.output] = rule.screen or rule_made_for[rule.output]
            spec.screen, spec.colour = nil, nil
            give_rule(spec)
        end
    end
end

function M.give_back(rules)
    for _, rule in ipairs(rules) do
        local mon = windows.monitor(rule.output)
        owed_to_absent[rule.screen] = not (mon and is_screen(rule.screen, mon)) and rule or nil
    end
    M.set(rules)
end

local function pay_who_returns(mon)
    for key, rule in pairs(owed_to_absent) do
        if is_screen(key, mon) then
            owed_to_absent[key] = nil
            local spec = {}
            for name, value in pairs(rule) do spec[name] = value end
            spec.output = mon.name
            return M.set({ spec })
        end
    end
end

-- Xwayland learns of a screen after Hyprland's event and tells nobody when it has: xrandr has to wait for it
local pending = countdown()
local function changed()
    pending.start(600, function()
        tell_main()
        apply_edges()
    end)
end

function M.start()
    local saved
    saved, may_write_closed = files.versioned(closed_path, 1)
    if type(saved.screens) == "table" then closed = saved.screens end
    active = hl.get_active_window() ~= nil
    M.read()
    read_fast_before_trials()
    hl.on("window.open", opened)
    hl.on("window.close", closing)
    hl.on("config.unload", writing.now)
    hl.on("window.active", function(win) active = win ~= nil end)
    for _, event in ipairs({ "window.open", "window.active", "window.fullscreen", "window.move_to_workspace",
        "workspace.move_to_monitor", "monitor.focused", "layer.opened" }) do
        hl.on(event, look)
    end
    hl.on("monitor.added", set_up)
    hl.on("monitor.added", follow_connector)
    hl.on("monitor.added", pay_who_returns)
    hl.on("monitor.added", offer)
    hl.on("monitor.added", changed)
    hl.on("monitor.removed", changed)
    hl.on("monitor.layout_changed", changed)
    hl.on("monitor.layout_changed", wake_vrr)
    hl.on("monitor.layout_changed", function() hl.dispatch(hl.dsp.event("muda-screens")) end)
    look()
    hl.on("hyprland.start", function()
        local mon = M.main()
        if mon then hl.dispatch(hl.dsp.focus({ monitor = mon.name })) end
        tell_x11()
    end)
end

return M
