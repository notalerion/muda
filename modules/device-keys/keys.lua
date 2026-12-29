-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Special keys of keyboards. keys.py works out what each key does and writes it to
-- STATE/muda/device-keys.binds.json; here it becomes binds, at login and after each change.
-- Loaded by hypr/hyprland/keybinds.lua, which goes on without it.

local json   = require("utils.json")
local vars   = require("variables")
local keymap = require("hyprland.keymap")

local M = {}
local handles = {}
local layouts = {} -- names of keyboards with a layout of their own

local function state(name)
    local dir = os.getenv("XDG_STATE_HOME")
    return (dir and dir ~= "" and dir or (os.getenv("HOME") or "") .. "/.local/state") .. "/muda/" .. name
end

local function read(path)
    local file = io.open(path)
    if not file then
        return nil
    end
    local text = file:read("a")
    file:close()
    local ok, data = pcall(json.decode, text)
    return ok and type(data) == "table" and data or nil
end

local actions = {}
for _, action in ipairs((read(debug.getinfo(1, "S").source:match("^@(.+)/[^/]+$") .. "/actions.json") or {}).actions or {}) do
    actions[action.id] = action
end

local function shell(text)
    hl.dispatch(hl.dsp.event("muda-shell>>" .. text))
end

local function quote(text)
    return "'" .. text:gsub("'", "'\\''") .. "'"
end

local function first(keys)
    while type(keys) == "table" do
        keys = keys[1]
    end
    return keys
end

local run
local jobs = {
    nothing = function() end,
    action = function(job)
        local action = actions[job.id]
        if not action then
            return
        elseif action.event then
            shell(action.event)
        else
            local does = keymap.action(action.key or first(vars[action.variable]) or "")
            if does then
                hl.dispatch(does)
            end
        end
    end,
    program = function(job) shell("event>>keys.program." .. job.app) end,
    keys = function(job)
        if keymap.run(job.keys) then
            return
        end
        local mods, key = job.keys:match("^(.*)%+%s*([^%s+]+)%s*$")
        hl.dispatch(hl.dsp.send_shortcut({ mods = (mods or ""):gsub("%s*%+%s*", " "), key = key or job.keys, window = "activewindow" }))
    end,
    -- wtype types it. Without that program: over the clipboard, pasted by Ctrl+V
    text = function(job)
        hl.dispatch(hl.dsp.exec_cmd("t=" .. quote(job.text) .. [[; if command -v wtype >/dev/null; then exec wtype -- "$t"; fi; printf %s "$t" | wl-copy >/dev/null 2>&1; exec hyprctl dispatch 'hl.dsp.send_shortcut({ mods = "CTRL", key = "V", window = "activewindow" })']]))
    end,
    macro = function(job)
        local function step(i)
            local now = job.steps[i]
            if not now then
                return
            end
            if now["do"] ~= "wait" then
                run(now)
            end
            hl.timer(function() step(i + 1) end, { timeout = math.max(30, math.min(5000, tonumber(now.ms) or 30)), type = "oneshot" })
        end
        step(1)
    end,
}

function run(job)
    local ok, trouble = pcall(jobs[job["do"]] or jobs.nothing, job)
    if not ok then
        print("device-keys: " .. tostring(trouble))
    end
end

--- Takes over what keys.py wrote
function M.read()
    for _, handle in ipairs(handles) do
        pcall(handle.remove, handle)
    end
    handles = {}
    local data = read(state("device-keys.binds.json")) or {}
    keymap.take(data.take or {})
    for _, bind in ipairs(data.binds or {}) do
        local job = bind.job
        local action = job["do"] == "action" and actions[job.id] or {}
        local flags = {
            locked = action.locked,
            repeating = action.repeating,
            -- The light, the fans and the like stay with this computer while the keyboard serves another one
            allow_input_capture = action.here,
        }
        if bind.only then
            flags.device = { inclusive = true, list = bind.only }
        elseif bind.except then
            flags.device = { inclusive = false, list = bind.except }
        end
        local ok, handle = pcall(hl.bind, bind.key, function() run(job) end, flags)
        if ok then
            handles[#handles + 1] = handle
        end
    end

    local before = layouts
    layouts = {}
    for _, own in ipairs(data.layouts or {}) do
        layouts[own.name] = true
        pcall(hl.device, { name = own.name, kb_layout = own.layout, kb_variant = own.variant })
    end
    for name in pairs(before) do
        if not layouts[name] then
            pcall(hl.device, { name = name, kb_layout = hl.get_config("input.kb_layout"), kb_variant = hl.get_config("input.kb_variant") })
        end
    end
end

--- "Press the key": nothing answers to keys, and each press says from which keyboard it came.
--- The window that asked gets the key itself. keymap.capture ends by itself after ten seconds
local asking = {}
function M.learn(on)
    for _, handle in ipairs(asking) do
        pcall(handle.remove, handle)
    end
    asking = {}
    keymap.capture(on)
    if not on or not hl.define_submap then
        return
    end
    hl.define_submap("mudakeys", function()
        for _, device in ipairs(hl.get_devices and hl.get_devices() or {}) do
            if device.type == "keyboard" and device.name then
                local ok, handle = pcall(hl.bind, "catchall", function() shell("event>>keys.from." .. device.name) end,
                    { non_consuming = true, locked = false, ignore_mods = true, device = { inclusive = true, list = { device.name } } })
                if ok then
                    asking[#asking + 1] = handle
                end
            end
        end
    end)
end

M.read()
_G.MUDA_KEYS = M
return M
