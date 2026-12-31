-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Keys the user changed (the shortcuts panel, shell/profiles/services/shortcuts.qml). Every bind is
-- made here under the key it is shipped with; keys.json says which other key it has now:
-- { "SUPER + V": "SUPER + B" }, "" for none. A change is taken over at once, without a reload.

local json = require("utils.json")

local M = {}
local own   = {}
local binds = {}
-- Keys that have another job (modules/device-keys): true on all keyboards, or { names of keyboards }
local taken = {}

local function path()
    local state = os.getenv("XDG_STATE_HOME")
    return (state and state ~= "" and state or (os.getenv("HOME") or "") .. "/.local/state") .. "/muda/keys.json"
end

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
    local file = io.open(path())
    if not file then
        return
    end
    local text = file:read("a")
    file:close()
    local ok, data = pcall(json.decode, text)
    if ok and type(data) == "table" then
        for from, to in pairs(data) do
            if type(from) == "string" and type(to) == "string" then
                own[M.id(from)] = to
            end
        end
        if not data.format and own["p+super"] then
            own[M.id("CTRL + SUPER + T")], own["p+super"] = own["p+super"], nil
        end
        own.format = nil
    end
end

local function make(bind)
    local key = own[M.id(bind.key)] or bind.key
    bind.now = key
    bind.handle = nil
    -- Hyprland lists a disabled bind like any other, so one that is off is taken away
    local away = taken[M.id(key)]
    if key == "" or not bind.enabled or away == true then
        return
    end
    local flags = bind.flags
    if away then
        flags = { device = { inclusive = false, list = away } }
        for name, value in pairs(bind.flags) do
            flags[name] = value
        end
    end
    local ok, handle = pcall(hl.bind, key, bind.action, flags)
    if not ok then -- written by hand and wrong: the shipped one
        bind.now = bind.key
        handle = hl.bind(bind.key, bind.action, bind.flags)
    end
    bind.handle = handle
end

local Bind = {}
Bind.__index = Bind

function Bind:set_enabled(on)
    if self.enabled == on then
        return
    end
    self.enabled = on
    if self.handle then
        self.handle:remove()
        self.handle = nil
    end
    make(self)
end

function Bind:remove()
    if self.handle then
        self.handle:remove()
        self.handle = nil
    end
    for i, bind in ipairs(binds) do
        if bind == self then
            table.remove(binds, i)
            return
        end
    end
end

--- Like hl.bind; `about` is the line of the shortcuts panel, "Group|What it does"
function M.bind(key, action, flags, about)
    local all = {}
    for name, value in pairs(flags or {}) do
        all[name] = value
    end
    -- The panel finds the shipped key in it
    all.description = about and (about .. "|" .. key) or all.description
    local bind = setmetatable({ key = key, action = action, flags = all, enabled = true }, Bind)
    make(bind)
    binds[#binds + 1] = bind
    return bind
end

--- Shipped keys step aside: { ["XF86AudioMute"] = true, ["Print"] = { "second-keyboard" } }
function M.take(keys)
    local before = taken
    taken = {}
    for key, who in pairs(keys) do
        taken[M.id(key)] = who
    end
    for _, bind in ipairs(binds) do
        local id = M.id(bind.now)
        if before[id] or taken[id] then
            if bind.handle then
                bind.handle:remove()
            end
            make(bind)
        end
    end
end

function M.given(key)
    for _, to in pairs(own) do
        if M.id(to) == M.id(key) then return true end
    end
    return false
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
    for _, bind in ipairs(binds) do
        if bind.enabled and bind.now ~= "" and M.id(bind.now) == id then
            hl.dispatch(bind.action)
            return true
        end
    end
    return false
end

--- Read keys.json again
function M.read()
    load()
    for _, bind in ipairs(binds) do
        if (own[M.id(bind.key)] or bind.key) ~= bind.now then
            if bind.handle then
                bind.handle:remove()
            end
            make(bind)
        end
    end
end

-- While the panel waits for a new key, nothing may answer to it. Ends by itself, so that a
-- shell that crashed there does not take all keys away
local waiting
function M.capture(on)
    if waiting then
        waiting:set_enabled(false)
        waiting = nil
    end
    if on then
        hl.dispatch(hl.dsp.submap("mudakeys"))
        waiting = hl.timer(function()
            waiting = nil
            hl.dispatch(hl.dsp.submap("reset"))
        end, { timeout = 10000, type = "oneshot" })
    else
        hl.dispatch(hl.dsp.submap("reset"))
    end
end

if hl.define_submap then
    hl.define_submap("mudakeys", function()
        hl.bind("CTRL + ALT + SHIFT + Escape", hl.dsp.submap("reset"))
    end)
end
load()

return M
