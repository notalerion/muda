-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Keys the user changed (the shortcuts panel, shell/profiles/services/shortcuts.qml). Every bind is
-- made here under the key it is shipped with; keys.json says which other key it has now:
-- { "SUPER + V": "SUPER + B" }, "" for none. A change is taken over at once, without a reload.
-- "programs" in it: { "firefox": { "key": "SUPER + F9", "name": "Firefox" } }, keys of the user's own that start a program.

local files = require("utils.files")

local M = {}
local own   = {}
local binds = {}
local programs = {}
-- Keys that have another job (modules/device-keys): true on all keyboards, or { names of keyboards }
local taken = {}
local a_window_has_all_keys = false

--- "SHIFT + ALT + Tab" and "ALT+SHIFT+TAB" are the same key
function M.id(key)
    local parts = {}
    for part in key:lower():gmatch("[^%s%+]+") do
        parts[#parts + 1] = part
    end
    table.sort(parts)
    return table.concat(parts, "+")
end

local function load()
    own = {}
    local data = files.read(files.lasting("keys.json"))
    local given = type(data.programs) == "table" and data.programs or {}
    for from, to in pairs(data) do
        if type(from) == "string" and type(to) == "string" then
            own[M.id(from)] = to
        end
    end
    if not data.format and own["p+super"] then
        own[M.id("CTRL + SUPER + T")], own["p+super"] = own["p+super"], nil
    end
    own.format = nil
    return given
end

local function rests(bind)
    return a_window_has_all_keys and not bind.flags.dont_inhibit
end

local function shipped(bind)
    return bind.keyless and "" or bind.key
end

local function chosen(bind)
    return not bind.program and own[M.id(bind.key)] or shipped(bind)
end

-- Hyprland raises nothing for a wrong key, it gives no handle: https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/lua/bindings/LuaBindingsToplevel.cpp
local function place(bind, key)
    bind.now = key
    -- Hyprland lists a disabled bind like any other, so one that is off is taken away
    local away = taken[M.id(key)]
    if key == "" or not bind.enabled or away == true then
        return true
    end
    local flags = bind.flags
    if away then
        flags = { device = { inclusive = false, list = away } }
        for name, value in pairs(bind.flags) do
            flags[name] = value
        end
    end
    local ok, handle = pcall(hl.bind, key, bind.action, flags)
    bind.handle = ok and handle or nil
    if bind.handle and rests(bind) then bind.handle:set_enabled(false) end
    return bind.handle ~= nil
end

local function drop(bind)
    if bind.handle then
        bind.handle:remove()
        bind.handle = nil
    end
end

local function make(bind)
    drop(bind)
    local key = chosen(bind)
    if not place(bind, key) and key ~= shipped(bind) then
        place(bind, shipped(bind))
    end
end

local function make_programs(given)
    for _, bind in ipairs(programs) do
        drop(bind)
    end
    programs = {}
    for program, about in pairs(given) do
        if type(about) == "table" and type(about.key) == "string" and about.key ~= "" then
            local bind = {
                program = program,
                key     = about.key,
                action  = hl.dsp.event("muda-shell>>event>>programkey." .. program),
                flags   = { description = "muda-program-key" },
                enabled = true,
            }
            make(bind)
            programs[#programs + 1] = bind
        end
    end
end

local function each(visit)
    for _, list in ipairs({ binds, programs }) do
        for _, bind in ipairs(list) do
            visit(bind)
        end
    end
end

local Bind = {}
Bind.__index = Bind

function Bind:set_enabled(on)
    if self.enabled == on then
        return
    end
    self.enabled = on
    make(self)
end

function Bind:remove()
    drop(self)
    for i, bind in ipairs(binds) do
        if bind == self then
            table.remove(binds, i)
            return
        end
    end
end

local function add(key, action, flags, about, keyless)
    local all = {}
    for name, value in pairs(flags or {}) do
        all[name] = value
    end
    -- The panel finds the shipped key in it
    all.description = about and (about .. "|" .. key) or all.description
    local bind = setmetatable({ key = key, action = action, flags = all, enabled = true, keyless = keyless }, Bind)
    make(bind)
    binds[#binds + 1] = bind
    return bind
end

--- Like hl.bind; `about` is the line of the shortcuts panel, "Group|What it does"
function M.bind(key, action, flags, about)
    return add(key, action, flags, about, false)
end

function M.bind_keyless(name, action, flags, about)
    return add(name, action, flags, about, true)
end

--- Shipped keys step aside: { ["XF86AudioMute"] = true, ["Print"] = { "second-keyboard" } }
function M.take(keys)
    local before = taken
    taken = {}
    for key, who in pairs(keys) do
        taken[M.id(key)] = who
    end
    each(function(bind)
        local id = M.id(bind.now)
        if before[id] or taken[id] then
            make(bind)
        end
    end)
end

function M.rest(on)
    if a_window_has_all_keys == on then return end
    a_window_has_all_keys = on
    each(function(bind)
        if bind.handle then bind.handle:set_enabled(not rests(bind)) end
    end)
end

function M.given(key)
    for _, to in pairs(own) do
        if M.id(to) == M.id(key) then return true end
    end
    for _, bind in ipairs(programs) do
        if M.id(bind.key) == M.id(key) then return true end
    end
    return false
end

function M.key_now(key)
    return own[M.id(key)] or key
end

--- The key that does this now, by its line in the shortcuts panel ("Windows|Full screen"); "" for none
function M.key_of(about)
    for _, bind in ipairs(binds) do
        local line = bind.flags.description or ""
        if bind.handle and bind.now ~= "" and line:sub(1, #about + 1) == about .. "|" then
            return bind.now
        end
    end
    return ""
end

--- What a key does as shipped, also when another took its place; nil if nothing
function M.action(key)
    local id = M.id(key)
    for _, bind in ipairs(binds) do
        if M.id(bind.key) == id then
            return bind.action
        end
    end
end

--- Does what a key does now. False if it is no shortcut
function M.run(key)
    local id = M.id(key)
    local action
    each(function(bind)
        if not action and bind.enabled and bind.now ~= "" and M.id(bind.now) == id then
            action = bind.action
        end
    end)
    if action then
        hl.dispatch(action)
    end
    return action ~= nil
end

--- Read keys.json again
function M.read()
    make_programs(load())
    for _, bind in ipairs(binds) do
        if chosen(bind) ~= bind.now then
            make(bind)
        end
    end
end

-- While the panel waits for a new key, nothing may answer to it. Ends by itself, so that a
-- shell that crashed there does not take all keys away
local waiting = require("utils.countdown")()
function M.capture(on)
    waiting.stop()
    hl.dispatch(hl.dsp.submap(on and "mudakeys" or "reset"))
    if on then
        waiting.start(10000, function()
            hl.dispatch(hl.dsp.submap("reset"))
            hl.dispatch(hl.dsp.event("muda-shell>>noKeyCame"))
        end)
    end
end

if hl.define_submap then
    hl.define_submap("mudakeys", function()
        hl.bind("CTRL + ALT + SHIFT + Escape", hl.dsp.submap("reset"))
    end)
end
make_programs(load())

return M
