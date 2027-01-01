-- SPDX-License-Identifier: GPL-3.0-or-later
-- Accents with a key: the key, then ' and e give é. xkb makes the key, each program puts the letters together.
-- Chosen in Settings > Language (shell/profiles/services/layouts.qml), kept in STATE/muda/layouts.json.
-- From: https://man.archlinux.org/man/xkeyboard-config.7, compose:*

local files   = require("utils.files")
local options = require("hyprland.keyboard_options")

local M = {}

local CODES = { ralt = 108, rctrl = 105, menu = 135, caps = 66 }

local chosen

local function is_own(option)
    return CODES[option:match("^compose:(%w+)$")] ~= nil
end

function M.set(key)
    chosen = CODES[key] and key or nil
    options.replace(is_own, chosen and "compose:" .. chosen)
end

function M.is_key(code)
    return chosen ~= nil and CODES[chosen] == code
end

function M.start()
    local kept = files.read(files.lasting("layouts.json"))
    if type(kept) == "table" and CODES[kept.compose] then M.set(kept.compose) end
end

return M
