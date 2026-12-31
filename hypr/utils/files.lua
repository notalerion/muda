-- SPDX-License-Identifier: GPL-3.0-or-later
-- Files of the desktop: where they lie, reading and writing them.
-- New: looked at utils/json.lua, which only turns text into tables and back; every file here had its own way to the disk.

local json = require("utils.json")

local M = {}

local function set(name)
    local value = os.getenv(name)
    return value ~= "" and value or nil
end

local function home(name)
    return (set("HOME") or "") .. "/" .. name
end

function M.config(name)
    return (set("XDG_CONFIG_HOME") or home(".config")) .. "/" .. name
end

function M.state(name)
    return (MUDA_STATE_HOME or set("XDG_STATE_HOME") or home(".local/state")) .. "/" .. name
end

function M.lasting(name)
    return M.state("muda/" .. name)
end

function M.session(name)
    local runtime, instance = set("XDG_RUNTIME_DIR"), set("HYPRLAND_INSTANCE_SIGNATURE")
    if not runtime then
        return "/tmp/" .. name
    end
    return instance and runtime .. "/hypr/" .. instance .. "/" .. name or runtime .. "/" .. name
end

function M.exists(path)
    local file = io.open(path)
    if file then
        file:close()
    end
    return file ~= nil
end

function M.text(path)
    local file = io.open(path)
    if not file then
        return nil
    end
    local text = file:read("a")
    file:close()
    return text
end

local function decoded(path)
    local ok, data = pcall(json.decode, M.text(path))
    return ok and type(data) == "table" and data or nil
end

local function last_good(path)
    return M.exists(path) and decoded((path:gsub("[^/]+$", "good/%0"))) or {}
end

function M.read(path)
    return decoded(path) or last_good(path)
end

local function shell_quoted(text)
    return "'" .. text:gsub("'", "'\\''") .. "'"
end

function M.write(path, data)
    local text, part = json.encode(data), path .. ".tmp"
    local file = io.open(part, "w")
    if not file then
        os.execute("mkdir -p " .. shell_quoted(path:match("^(.+)/") or "."))
        file = io.open(part, "w")
    end
    if not file then
        return false
    end
    local written = file:write(text)
    return file:close() and written and os.rename(part, path) or false
end

return M
