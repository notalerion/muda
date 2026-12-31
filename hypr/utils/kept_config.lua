-- SPDX-License-Identifier: GPL-3.0-or-later
-- Settings of Hyprland that somebody takes for a while: what they were before, and giving that back.
-- New: looked at utils/functions.lua, whose merge knows no way back.

local M = {}

local SIDES = { "colors", "top", "right", "bottom", "left" }

local function is_one_value(tbl)
    if tbl[1] ~= nil or next(tbl) == nil or tbl.x ~= nil and tbl.y ~= nil then
        return true
    end
    for _, side in ipairs(SIDES) do
        if tbl[side] ~= nil then
            return true
        end
    end
    return false
end

local function each_setting(tbl, prefix, visit)
    for name, value in pairs(tbl) do
        local key = prefix .. name
        if type(value) ~= "table" or is_one_value(value) or hl.get_config(key) ~= nil then
            visit(key)
        else
            each_setting(value, key .. ".", visit)
        end
    end
end

local function put(root, key, value)
    local path, last = key:match("^(.*)%.([^.]+)$")
    for name in (path or ""):gmatch("[^.]+") do
        root[name] = root[name] or {}
        root = root[name]
    end
    root[last or key] = value
end

function M.take(before, config)
    each_setting(config, "", function(key)
        if before[key] == nil then
            before[key] = hl.get_config(key)
        end
    end)
    hl.config(config)
end

function M.give_back(before)
    local all = {}
    for key, value in pairs(before) do
        put(all, key, value)
    end
    if pcall(hl.config, all) then
        return {}
    end
    local refused = {}
    for key, value in pairs(before) do
        local one = {}
        put(one, key, value)
        local ok, why = pcall(hl.config, one)
        if not ok then
            refused[#refused + 1] = key .. ": " .. tostring(why)
        end
    end
    return refused
end

return M
