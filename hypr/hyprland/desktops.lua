-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Desktops on several screens, numbered 1, 2, 3... One engine, four ways to share them:
--
--   way        desktops of a screen          when one screen changes
--   separate   its own (macOS)               the others stay
--   linked     one row for all (Windows)     all change together
--   shared     any of one list (xmonad)      one shown elsewhere changes places with it
--   main       only the main screen has any  the others keep their windows (GNOME)
--
-- A desktop is a Hyprland workspace. Each screen owns a block of workspace ids, so an id tells
-- which screen the desktop belongs to, also while that screen is unplugged. People never see
-- the ids: a desktop's number is its place in list(). shell/services/Hypr.qml has the same rule.
--
-- The idea of one id range per monitor, the linked mode and the way back after a reconnect are
-- adapted from split-monitor-workspaces (https://github.com/zjeffer/split-monitor-workspaces),
-- BSD-3-Clause; its notice: desktops.LICENSE.

local json = require("utils.json")

local M     = {}
local BLOCK = 10000
local state = { top = 1, screens = {}, names = {}, shown = {}, homes = {}, closed = {}, originals = {},
    owners = {}, sticky = {}, places = {} }
local WAYS   = { separate = true, linked = true, shared = true, main = true }
local way    = "separate"
local linked = false -- way == "linked"
local busy   = false

-- ── State: lives as long as this Hyprland, through reloads ────

local function state_path()
    if MUDA_DESKTOPS_STATE then return MUDA_DESKTOPS_STATE end
    local dir, id = os.getenv("XDG_RUNTIME_DIR"), os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
    return dir and id and (dir .. "/hypr/" .. id .. "/muda-desktops.json") or nil
end

local saved
local function save()
    local path = state_path()
    state.way, state.block = way, BLOCK
    local ok, text = pcall(json.encode, state)
    if not path or not ok or text == saved then return end
    local file = io.open(path .. ".tmp", "w")
    if not file then return end
    file:write(text)
    file:close()
    if os.rename(path .. ".tmp", path) then
        saved = text
        hl.dispatch(hl.dsp.event("muda-desktops"))
    end
end

local function load()
    local file = state_path() and io.open(state_path(), "r")
    if not file then return end
    local ok, read = pcall(json.decode, file:read("a"))
    file:close()
    if not ok or type(read) ~= "table" then return end
    for key, default in pairs(state) do
        if type(read[key]) == type(default) then state[key] = read[key] end
    end
end

-- ── Screens and their blocks ──────────────────────────────────

local function usable(mon)
    return mon and mon.name and mon.name ~= "FALLBACK" and mon.enabled ~= false and not mon.is_mirror
end

local function screens()
    local out = {}
    for _, mon in ipairs(hl.get_monitors() or {}) do
        if usable(mon) then out[#out + 1] = mon end
    end
    return out
end

--- The screen with the pointer: the keys act there
local function here()
    local mon = hl.get_monitor_at_cursor()
    return usable(mon) and mon or hl.get_active_monitor()
end

local function named(name)
    for _, mon in ipairs(screens()) do
        if mon.name == name then return mon end
    end
end

local function main_screen()
    local ok, displays = pcall(require, "hyprland.displays")
    local mon = ok and displays.main and displays.main()
    return usable(mon) and mon or screens()[1]
end

--- The screen that a request is for
local function screen(name)
    if way == "main" then return main_screen() end
    return name and name ~= "" and named(name) or here()
end

local function base_of(mon)
    local n = state.screens[mon.name]
    if not n then
        n = 0
        for _, used in pairs(state.screens) do n = math.max(n, used + 1) end
        state.screens[mon.name] = n
    end
    return n * BLOCK
end

local function block_of(id) return (id - 1) // BLOCK * BLOCK end
local function offset_of(id) return (id - 1) % BLOCK + 1 end

--- Name of the screen a desktop belongs to: the one it was moved to, or that of its block
local function owner_name(id)
    if state.owners[tostring(id)] and not linked then return state.owners[tostring(id)] end
    for name, n in pairs(state.screens) do
        if n * BLOCK == block_of(id) then return name end
    end
end

--- The same when it is connected
local function owner(id)
    local name = owner_name(id)
    return name and named(name)
end

--- Numbered workspaces of a screen, or of all
local function workspaces(mon)
    local out = {}
    for _, ws in ipairs(hl.get_workspaces() or {}) do
        if not ws.special and type(ws.id) == "number" and ws.id > 0
            and (not mon or ws.monitor and ws.monitor.name == mon.name) then
            out[#out + 1] = ws
        end
    end
    return out
end

local function active_id(mon)
    local ws = mon.active_workspace
    return ws and type(ws.id) == "number" and ws.id > 0 and ws.id or nil
end

--- Ids of the desktops of a screen, in order: its own, then those of unplugged screens
function M.list(mon)
    local out, base, seen = {}, base_of(mon), {}
    for _, ws in ipairs(workspaces(way ~= "linked" and way ~= "shared" and mon or nil)) do
        local id = linked and base + offset_of(ws.id) or ws.id
        if not seen[id] then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    table.sort(out, function(a, b)
        if way ~= "shared" then
            local own_a, own_b = owner_name(a) == mon.name, owner_name(b) == mon.name
            if own_a ~= own_b then return own_a end
        end
        return a < b
    end)
    return out
end

local function index_of(list, id)
    for i, other in ipairs(list) do
        if other == id then return i end
    end
end

-- ── Moving ────────────────────────────────────────────────────

-- Hyprland throws the pointer to the middle of the screen a shown desktop goes to, also with cursor:no_warps:
-- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/state/workspace/PlacementController.cpp#L366
local function keeping_pointer(run)
    local hand = hl.get_config("cursor.no_warps") and hl.get_cursor_pos()
    run()
    local now = hand and hl.get_cursor_pos()
    if now and (now.x ~= hand.x or now.y ~= hand.y) then
        hl.dispatch(hl.dsp.cursor.move({ x = hand.x, y = hand.y }))
    end
end

local function place(id, mon)
    local ws = hl.get_workspace(tostring(id))
    if ws and ws.monitor and ws.monitor.name ~= mon.name then
        keeping_pointer(function()
            hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = mon.name }))
        end)
    end
end

local function move_window(win, id, mon)
    hl.dispatch(hl.dsp.window.move({ window = win, workspace = tostring(id), follow = false }))
    place(id, mon)
end

local function windows_of(id)
    return hl.get_workspace(tostring(id)) and hl.get_workspace_windows(tostring(id)) or {}
end

--- Show a desktop on a screen that keeps its focus or not
local function show(mon, id, focus)
    local ws = hl.get_workspace(tostring(id))
    if ws and ws.monitor and ws.monitor.name ~= mon.name and active_id(ws.monitor) == id then
        -- Seen on another screen: the two change places
        hl.dispatch(hl.dsp.workspace.swap_monitors({ monitor1 = ws.monitor.name, monitor2 = mon.name }))
    end
    if active_id(mon) ~= id then
        if hl.get_workspace(tostring(id)) then
            place(id, mon)
            if not focus then
                mon:set_workspace(tostring(id))
                return
            end
        else
            -- A new workspace appears on the focused screen
            local before = hl.get_active_monitor()
            if not before or before.name ~= mon.name then
                hl.dispatch(hl.dsp.focus({ monitor = mon.name }))
            end
            hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
            place(id, mon)
            if not focus and before and before.name ~= mon.name then
                hl.dispatch(hl.dsp.focus({ monitor = before.name }))
            end
            return
        end
        hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
    elseif focus then
        local now = hl.get_active_monitor()
        if not now or now.name ~= mon.name then
            hl.dispatch(hl.dsp.focus({ monitor = mon.name }))
        end
    end
end

--- With one row across all screens: the others follow
local function follow(mon, id)
    if not linked then return end
    for _, other in ipairs(screens()) do
        if other.name ~= mon.name then
            show(other, base_of(other) + offset_of(id), false)
        end
    end
end

local function quietly(run)
    if busy then return end
    busy = true
    local ok, err = pcall(run)
    busy = false
    save()
    if not ok then print("[muda desktops] " .. tostring(err)) end
end

local function go(mon, id)
    quietly(function()
        follow(mon, id)
        show(mon, id, true)
    end)
end

local function fresh_id(mon)
    for _, ws in ipairs(workspaces()) do state.top = math.max(state.top, offset_of(ws.id)) end
    state.top = state.top + 1
    local base = base_of(mon)
    if way == "shared" then -- the end of the one list
        for _, ws in ipairs(workspaces()) do base = math.max(base, block_of(ws.id)) end
    end
    return base + state.top
end

--- Desktop N of a screen; past the last one, a new one
local function numbered(mon, n)
    local list = M.list(mon)
    if list[n] then return list[n] end
    -- An empty one goes away when it is left, so a second empty one would be the same again
    local now = active_id(mon)
    if now and now == list[#list] and #windows_of(now) == 0 then return now end
    return fresh_id(mon)
end

--- Ids of the desktops 1 to count of a screen, also of those that are not there yet (reopen.lua)
function M.reserve(mon, count)
    local ids = M.list(mon)
    for i = #ids + 1, count do ids[i] = linked and base_of(mon) + i or fresh_id(mon) end
    save()
    return ids
end

-- ── What keys and the shell ask for. `name`: a screen, or the one with the pointer ──

function M.focus(n, name)
    local mon = screen(name)
    if mon then go(mon, numbered(mon, n)) end
end

function M.focus_id(id, name)
    id = tonumber(id)
    local ws  = id and hl.get_workspace(tostring(id))
    local mon = ws and (way == "separate" or way == "main") and ws.monitor or screen(name)
    if id and mon then go(mon, id) end
end

function M.step(by, name)
    local mon  = screen(name)
    local list = mon and M.list(mon) or {}
    local at   = mon and index_of(list, active_id(mon))
    if at and list[at + by] then go(mon, list[at + by]) end
end

function M.new(name)
    local mon = screen(name)
    if mon then go(mon, fresh_id(mon)) end
end

--- A window to desktop N; N "new": a new one; "+1", "-1": beside
function M.move(n, options)
    options = options or {}
    local win = options.window and hl.get_window(options.window) or not options.window and hl.get_active_window()
    local mon = win and screen(options.screen)
    if not mon then return end
    local list, id = M.list(mon), nil
    if n == "new" then
        id = fresh_id(mon)
    elseif n == "+1" or n == "-1" then
        local at = index_of(list, active_id(mon))
        id = at and list[at + tonumber(n)]
    else
        id = numbered(mon, n)
    end
    if not id then return end
    quietly(function() move_window(win, id, mon) end)
    if options.follow then go(mon, id) end
end

function M.move_id(address, id)
    local win = hl.get_window(address)
    id = tonumber(id)
    if not win or not id then return end
    local ws  = hl.get_workspace(tostring(id))
    local mon = ws and ws.monitor or owner(id) or win.monitor
    quietly(function() move_window(win, id, mon) end)
end

--- Its windows go to the desktop beside it
function M.close(id, name)
    local ws   = id and hl.get_workspace(tostring(id))
    local mon  = ws and (way == "separate" or way == "main") and ws.monitor or screen(name)
    if not mon then return end
    id = tonumber(id) or active_id(mon)
    local list = M.list(mon)
    local at   = index_of(list, id)
    local to   = at and (list[at - 1] or list[at + 1])
    if not to then return end
    local all = linked and screens() or { mon }
    for _, each in ipairs(all) do
        local from   = linked and base_of(each) + offset_of(id) or id
        local target = linked and base_of(each) + offset_of(to) or to
        quietly(function()
            state.closed[tostring(from)] = target
            for _, win in ipairs(windows_of(from)) do move_window(win, target, each) end
        end)
    end
    if active_id(mon) == id then go(mon, to) end
end

--- The screen after the one with the pointer
local function next_screen(by)
    local all, now = screens(), here()
    table.sort(all, function(a, b) return a.x < b.x or a.x == b.x and a.y < b.y end)
    for i, mon in ipairs(all) do
        if now and mon.name == now.name then return all[(i - 1 + (by or 1)) % #all + 1] end
    end
end

--- A whole desktop to another screen, by name or +1/-1; without id the one in use
function M.send(id, name)
    local to = type(name) == "string" and named(name) or next_screen(tonumber(name))
    id = tonumber(id) or here() and active_id(here())
    local ws   = id and hl.get_workspace(tostring(id))
    local from = linked and id and owner(id) or ws and ws.monitor
    if not to or not from or from.name == to.name then return end
    quietly(function()
        if linked then
            for _, win in ipairs(windows_of(id)) do move_window(win, base_of(to) + offset_of(id), to) end
            return
        end
        if way == "separate" then
            local list = M.list(from)
            local at   = index_of(list, id)
            state.owners[tostring(id)] = to.name
            if active_id(from) == id then
                show(from, at and (list[at - 1] or list[at + 1]) or fresh_id(from), false)
            end
        end
        show(to, id, true)
    end)
    M.start()
end

--- A window to the desktop shown on another screen
function M.window_to_screen(address, name)
    local win = address and hl.get_window(address) or not address and hl.get_active_window()
    local to  = type(name) == "string" and named(name) or next_screen(tonumber(name))
    if not win or not to or not active_id(to) or win.monitor and win.monitor.name == to.name then return end
    quietly(function() move_window(win, active_id(to), to) end)
    hl.dispatch(hl.dsp.focus({ window = win }))
end

--- Shown on all desktops of its screen: one window, or with `program` all of its program,
--- also those that open later
function M.pin(address, program)
    local win = hl.get_window(address)
    if not win then return end
    local all, on = { win }, not win.pinned
    if program then
        on  = not state.sticky[win.class]
        all = {}
        state.sticky[win.class] = on or nil
        for _, other in ipairs(hl.get_windows() or {}) do
            if other.class == win.class then all[#all + 1] = other end
        end
    end
    for _, each in ipairs(all) do
        -- Hyprland keeps only floating windows in sight
        if on and not each.floating then hl.dispatch(hl.dsp.window.float({ action = "on", window = each })) end
        hl.dispatch(hl.dsp.window.pin({ action = on and "on" or "off", window = each }))
    end
    save()
end

function M.rename(id, name)
    local key = tostring(linked and offset_of(tonumber(id)) or id)
    name = tostring(name or ""):gsub("%c", " "):gsub("^%s+", ""):gsub("%s+$", "")
    state.names[key] = name ~= "" and name:sub(1, 200) or nil
    save()
end

--- Where a window that was put aside belongs now: its desktop may have been closed since
function M.resolve(selector)
    local id = tonumber(selector)
    for _ = 1, 100 do
        local to = id and not hl.get_workspace(tostring(id)) and state.closed[tostring(id)]
        if not to then break end
        id, selector = to, tostring(to)
    end
    return selector
end

-- ── Screens come and go ───────────────────────────────────────
-- No workspace rule ties an id to a screen: a reload applies the rules again and would move
-- desktops, and their windows would stay outside.

local leaving = {}

local function rect_on(win, mon)
    return { x = win.at.x - mon.x, y = win.at.y - mon.y, w = win.size.x, h = win.size.y }
end

local function same(a, b)
    return math.abs(a.x - b.x) <= 2 and math.abs(a.y - b.y) <= 2
        and math.abs(a.w - b.w) <= 2 and math.abs(a.h - b.h) <= 2
end

local function free(win)
    return win.floating and win.mapped ~= false and win.monitor and (tonumber(win.fullscreen) or 0) == 0
        and not (win.workspace and win.workspace.special)
end

local function leave(ws)
    local home = owner_name(ws.id)
    if not ws.monitor or not home or home == ws.monitor.name then return end
    local into = ws.monitor.name == "FALLBACK" and state.places or leaving
    for _, win in ipairs(windows_of(ws.id)) do
        if free(win) and not require("hyprland.snap").get_entry(win) then
            local now, kept = rect_on(win, win.monitor), state.places[win.address]
            if not kept then
                now.home = home
                into[win.address] = now
            elseif kept.rest and not same(kept.rest, now) then
                state.places[win.address] = nil
            else
                kept.rest = nil
            end
        end
    end
end

local function gone(name)
    for address, kept in pairs(leaving) do
        if kept.home == name then state.places[address] = kept end
    end
    leaving = {}
end

local function stand(desktops_are_home)
    local displays, waiting = require("hyprland.displays"), {}
    for address, kept in pairs(state.places) do
        local win = hl.get_window("address:" .. address)
        local seen = win and free(win)
        if not win or seen and kept.rest and not same(kept.rest, rect_on(win, win.monitor))
            or desktops_are_home and named(kept.home) and not (seen and win.monitor.name == kept.home) then
            state.places[address] = nil
        elseif seen then
            waiting[address] = win
        end
    end
    displays.gather()
    for address, win in pairs(waiting) do
        local kept, mon = state.places[address], win.monitor
        local back = { x = mon.x + kept.x, y = mon.y + kept.y, w = kept.w, h = kept.h }
        if mon.name == kept.home and displays.stands(win, back) then
            hl.dispatch(hl.dsp.window.resize({ window = win, x = back.w, y = back.h, relative = false }))
            hl.dispatch(hl.dsp.window.move({ window = win, x = back.x, y = back.y, relative = false }))
            state.places[address] = nil
        else
            kept.rest = rect_on(win, mon)
        end
    end
end

--- What an unplugged screen showed stays in sight: its windows join the desktop shown here. With one row
--- across all screens each of its desktops joins the same one here
local function join_orphans()
    local mon = hl.get_active_monitor()
    if not usable(mon) then mon = screens()[1] end
    if not mon or way == "shared" then return end
    for _, ws in ipairs(workspaces()) do
        local home = owner_name(ws.id)
        local into = linked and base_of(mon) + offset_of(ws.id) or active_id(mon)
        local was_seen = home and state.shown[home] == ws.id
        if not owner(ws.id) and (linked or was_seen) and into and into ~= ws.id then
            for _, win in ipairs(windows_of(ws.id)) do
                state.homes[win.address] = { id = ws.id, into = into }
                move_window(win, into, mon)
            end
        end
    end
end

--- They go back when it returns, but for those that were moved to another desktop meanwhile
local function send_home()
    for address, guest in pairs(state.homes) do
        local home = type(guest) == "table" and owner(guest.id)
        if home then
            local win = hl.get_window("address:" .. address)
            if win and win.workspace and win.workspace.id == guest.into then move_window(win, guest.id, home) end
            state.homes[address] = nil
        end
    end
end

--- First time for this screen: what it shows moves into its own block of ids
local function adopt(mon)
    local base, now = base_of(mon), active_id(mon)
    for _, ws in ipairs(workspaces(mon)) do
        if block_of(ws.id) ~= base then
            local id = base + offset_of(ws.id)
            for _, win in ipairs(windows_of(ws.id)) do
                state.originals[tostring(id)] = ws.id
                move_window(win, id, mon)
            end
            if ws.id == now and hl.get_workspace(tostring(id)) then state.shown[mon.name] = id end
        end
    end
end

--- Bring every desktop to the screen where the chosen way wants it. `arrived`: just plugged in
local function settle(arrived)
    local all = screens()
    if #all == 0 then return end
    local fresh = {}
    for _, mon in ipairs(all) do
        if not state.screens[mon.name] then
            adopt(mon)
            fresh[mon.name] = true
        end
    end
    send_home()
    local first = way == "main" and main_screen() or nil

    -- What each screen shows comes first, so that nothing visible is taken away from it
    local focused = hl.get_active_monitor()
    for _, mon in ipairs(all) do
        local now, base = active_id(mon), base_of(mon)
        local want      = now
        local back      = fresh[mon.name] or arrived == mon.name
        if linked then
            local lead = usable(focused) and focused.name ~= arrived and focused or all[1]
            want = base + offset_of(active_id(lead) or 1)
        elseif way == "separate" or back then
            local home = now and owner_name(now)
            if back or not now or home ~= mon.name and named(home or "") then
                local was = state.shown[mon.name]
                want = nil
                if was and hl.get_workspace(tostring(was)) and owner_name(was) == mon.name then want = was end
                for _, ws in ipairs(workspaces()) do
                    if not want and owner_name(ws.id) == mon.name then want = ws.id end
                end
                want = want or (hl.get_workspace(tostring(base + 1)) and fresh_id(mon) or base + 1)
            end
        end
        if want and want ~= now then show(mon, want, false) end
        state.shown[mon.name] = active_id(mon)
    end

    for _, ws in ipairs(workspaces()) do
        local at = ws.monitor
        if way == "separate" or linked then
            local home        = owner(ws.id)
            local placeholder = at and at.name == "FALLBACK" and active_id(at) == ws.id
            if home and at and home.name ~= at.name and not placeholder then place(ws.id, home) end
        elseif way == "main" and first and at and at.name ~= first.name and active_id(at) ~= ws.id then
            place(ws.id, first)
        end
    end

    join_orphans()
    stand(true)
end

function M.start() quietly(settle) end

--- What the user chose in Settings > Multitasking (shell/profiles/services/multitasking.qml)
function M.read_options()
    local base = os.getenv("XDG_STATE_HOME")
    if not base or base == "" then base = (os.getenv("HOME") or "") .. "/.local/state" end
    local file = io.open(base .. "/muda/multitasking.json", "r")
    local chosen
    if file then
        local ok, read = pcall(json.decode, file:read("a"))
        file:close()
        chosen = ok and type(read) == "table" and read.desktops or nil
    end
    chosen = WAYS[chosen] and chosen or "separate"
    if chosen ~= way then
        if way == "shared" then -- each belongs to the screen where it is now
            for _, ws in ipairs(workspaces()) do
                state.owners[tostring(ws.id)] = ws.monitor and ws.monitor.name or nil
            end
        elseif chosen == "linked" then
            state.owners = {}
        end
        way, linked = chosen, chosen == "linked"
        if next(state.screens) then M.start() end
    end
    save()
end

--- Back to the plain numbers of Hyprland, for a session that is not ours (tools/live)
function M.restore()
    for id, old in pairs(state.originals) do
        for _, win in ipairs(windows_of(id)) do
            hl.dispatch(hl.dsp.window.move({ window = win, workspace = tostring(old), follow = false }))
        end
    end
    if state_path() then os.remove(state_path()) end
end

load()
M.read_options()

hl.on("monitor.added", function(mon) quietly(function() settle(mon.name) end) end)
-- Hyprland sends it also in the middle of a new screen, before the desktops are back on it:
-- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/output/Monitor.cpp#L336
hl.on("monitor.layout_changed", function() quietly(stand) end)
hl.on("monitor.removed", function(mon)
    gone(mon and mon.name)
    M.start()
end)
hl.on("workspace.move_to_monitor", function(ws)
    if ws and not ws.special and type(ws.id) == "number" and ws.id > 0 then leave(ws) end
end)
hl.on("config.reloaded", function() M.start() end)
hl.on("window.open", function(win)
    if win and state.sticky[win.class] and not win.pinned then
        if not win.floating then hl.dispatch(hl.dsp.window.float({ action = "on", window = win })) end
        hl.dispatch(hl.dsp.window.pin({ action = "on", window = win }))
    end
end)
hl.on("workspace.active", function(ws)
    if not ws or ws.special or type(ws.id) ~= "number" or ws.id < 1 then return end
    local mon = ws.monitor
    if not usable(mon) or not state.screens[mon.name] then return end
    if owner_name(ws.id) == mon.name then state.shown[mon.name] = ws.id end
    if busy then return end
    -- Reached another way, such as a window chosen with Alt+Tab
    quietly(function() follow(mon, ws.id) end)
end)
return M
