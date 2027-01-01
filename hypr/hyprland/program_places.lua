-- SPDX-License-Identifier: GPL-3.0-or-later
-- "Always open here": the screen and desktop a person chose for a program (shell/profiles/services/programPlaces.qml), as
-- window rules of Hyprland. A rule rests while a window of its program is open, so a second one stays with the first, and
-- while its screen is away.
-- New: looked at hidden.lua (a rule for each program) and reopen.lua (places after signing in).

local classes  = require("utils.class")
local files    = require("utils.files")
local keys     = require("utils.screens")
local windows  = require("utils.windows")
local desktops = require("hyprland.desktops")
local typing   = require("hyprland.typing")

local M = {}

local SIGNING_IN_MS = 60000

local chosen, rules = {}, {}
local nameless = {}
local signing_in = require("utils.countdown")()

local function screen_of(key, gone)
    local parts, found = keys.parts(key), nil
    for _, mon in ipairs(windows.monitors()) do
        if mon.name ~= gone and (parts.screen == "desc:" .. (mon.description or "") or parts.screen == mon.name) then
            if mon.name == parts.connector then return mon end
            found = found or mon
        end
    end
    return found
end

local function open_classes(leaving)
    local out = {}
    for _, win in ipairs(hl.get_windows() or {}) do
        if win.mapped ~= false and not (leaving and win.address == leaving.address) then out[win.class] = true end
    end
    return out
end

local function targets(gone)
    local out, numbers, monitors = {}, {}, {}
    for _, place in ipairs(chosen) do
        local mon = screen_of(place.screen, gone)
        if mon then
            out[#out + 1] = { class = place.class, desktop = place.desktop, screen = mon.name }
            monitors[mon.name] = mon
            numbers[mon.name] = numbers[mon.name] or {}
            table.insert(numbers[mon.name], place.desktop)
        end
    end
    local ids = {}
    for name, mon in pairs(monitors) do ids[name] = desktops.ahead(mon, numbers[name]) end
    for _, target in ipairs(out) do target.id = ids[target.screen][target.desktop] end
    return out
end

local function rule_for(target)
    local silent = signing_in.runs() and " silent" or ""
    local name = string.format("muda-place-%s-%s-%d%s", target.class, target.screen, target.id, silent)
    rules[name] = rules[name] or {
        on   = true,
        rule = hl.window_rule({
            name      = name,
            match     = { class = classes.exactly(target.class) },
            monitor   = target.screen .. silent,
            workspace = target.id .. silent,
        }),
    }
    return name
end

local function refresh(leaving, gone)
    if #chosen == 0 and not next(rules) then return end
    local open, wanted = open_classes(leaving), {}
    for _, target in ipairs(targets(gone)) do
        if target.id and (signing_in.runs() or not open[target.class]) then wanted[rule_for(target)] = true end
    end
    for name, each in pairs(rules) do
        local on = wanted[name] == true
        if each.on ~= on then
            each.on = on
            each.rule:set_enabled(on)
        end
    end
end

--- Programs start by themselves now: each goes to its place, all its windows too, and the view stays where it is
function M.signing_in()
    signing_in.start(SIGNING_IN_MS, refresh)
    refresh()
end

local function opened(win)
    if win and (win.class or "") == "" then nameless[win.address] = true end
    refresh()
end

local function named(win)
    if win and nameless[win.address] and (win.class or "") ~= "" then
        nameless[win.address] = nil
        local is_first = signing_in.runs() or not open_classes(win)[win.class]
        for _, target in ipairs(is_first and targets() or {}) do
            if target.class == win.class and target.id then
                desktops.move_id("address:" .. tostring(win.address), target.id)
                if not signing_in.runs() and not typing.waits(win) then desktops.focus_id(target.id, target.screen) end
                break
            end
        end
    end
    refresh()
end

local function closed(win)
    if win then nameless[win.address] = nil end
    refresh(win)
end

function M.decides(win)
    for _, place in ipairs(chosen) do
        if place.class == win.class then return screen_of(place.screen) ~= nil end
    end
    return false
end

function M.read()
    chosen = {}
    local kept = files.read(files.lasting("program-places.json")).programs
    for _, place in ipairs(type(kept) == "table" and kept or {}) do
        local desktop = type(place) == "table" and math.tointeger(tonumber(place.desktop))
        if desktop and desktop > 0 and type(place.class) == "string" and place.class ~= "" and type(place.screen) == "string" then
            chosen[#chosen + 1] = { class = place.class, screen = place.screen, desktop = desktop }
        end
    end
    refresh()
end

function M.start()
    M.read()
    hl.on("hyprland.start", M.signing_in)
    hl.on("window.open", opened)
    hl.on("window.class", named)
    hl.on("window.close", closed)
    hl.on("monitor.removed", function(mon) refresh(nil, mon and mon.name) end)
    for _, event in ipairs({ "window.move_to_workspace", "workspace.active",
        "workspace.move_to_monitor", "monitor.added", "monitor.layout_changed", "config.reloaded" }) do
        hl.on(event, function() refresh() end)
    end
end

return M
