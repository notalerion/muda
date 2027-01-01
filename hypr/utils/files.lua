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

function M.data(name)
    return (set("XDG_DATA_HOME") or home(".local/share")) .. "/" .. name
end

function M.cache(name)
    return (set("XDG_CACHE_HOME") or home(".cache")) .. "/" .. name
end

function M.state(name)
    return (set("XDG_STATE_HOME") or home(".local/state")) .. "/" .. name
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

M.release = set("MUDA_RELEASE")

M.modules = os.getenv("MUDA_MODULES_ROOT")
    or (debug.getinfo(1, "S").source:match("^@(.+)/utils/[^/]+$") or ".") .. "/../modules"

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

--- What a file of ours holds in this version, and whether it may be written: that of another version stays as it is
function M.versioned(path, version)
    local data = M.read(path)
    local ours = data.version == version
    return ours and data or {}, ours or data.version == nil
end

function M.quoted(text)
    return "'" .. text:gsub("'", "'\\''") .. "'"
end

function M.put(path, text)
    local part = path .. ".tmp"
    local file = io.open(part, "w")
    if not file then
        os.execute("mkdir -p " .. M.quoted(path:match("^(.+)/") or "."))
        file = io.open(part, "w")
    end
    if not file then
        return false
    end
    local written = file:write(text)
    return file:close() and written and os.rename(part, path) or false
end

function M.write(path, data)
    return M.put(path, json.encode(data))
end

return M
