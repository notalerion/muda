-- SPDX-License-Identifier: GPL-3.0-or-later
-- Pure-Lua 5.4 reader for modules/apps/styles/<style>.json (+ user overrides).
-- Single source of truth for Hyprland title bars (hyprbars): resolves style
-- icon names and rewrites window titles (e.g. KCalc -> Calculator,
-- "notes.txt — KWrite" -> "notes.txt — Notepad") with zero subprocess forks.

local M = {}

local HOME = os.getenv("HOME") or ""

local function exists(path)
    local f = io.open(path, "r")
    if f then
        f:close()
    end
    return f ~= nil
end

local function read_file(path)
    local f = io.open(path, "r")
    if not f then
        return nil
    end
    local text = f:read("*a")
    f:close()
    return text
end

local function normalize_key(s)
    if type(s) ~= "string" then
        return ""
    end
    s = s:match("^%s*(.-)%s*$"):lower()
    if s:sub(-8) == ".desktop" then
        s = s:sub(1, -9)
    end
    return s
end

local function short_stem(id)
    local n = normalize_key(id)
    return n:match("%.([^%.]+)$") or n
end

-- Minimal JSON decoder for format-1 style maps (objects, arrays, strings, bools, numbers, null).
local function decode_json(src)
    if type(src) ~= "string" then
        return nil
    end
    local pos, len = 1, #src

    local function skip_ws()
        local _, e = src:find("^[ \t\r\n]+", pos)
        if e then
            pos = e + 1
        end
    end

    local parse_value

    local function parse_string()
        pos = pos + 1 -- skip opening "
        local out = {}
        while pos <= len do
            local ch = src:sub(pos, pos)
            if ch == '"' then
                pos = pos + 1
                return table.concat(out)
            elseif ch == "\\" then
                pos = pos + 1
                local esc = src:sub(pos, pos)
                pos = pos + 1
                if esc == '"' or esc == "\\" or esc == "/" then
                    out[#out + 1] = esc
                elseif esc == "n" then
                    out[#out + 1] = "\n"
                elseif esc == "r" then
                    out[#out + 1] = "\r"
                elseif esc == "t" then
                    out[#out + 1] = "\t"
                elseif esc == "u" then
                    local hex = src:sub(pos, pos + 3)
                    pos = pos + 4
                    local cp = tonumber(hex, 16)
                    if cp then
                        out[#out + 1] = utf8.char(cp)
                    end
                else
                    out[#out + 1] = esc
                end
            else
                local s, e = src:find('^[^"\\]+', pos)
                if s then
                    out[#out + 1] = src:sub(s, e)
                    pos = e + 1
                else
                    break
                end
            end
        end
        return nil
    end

    local function parse_array()
        pos = pos + 1 -- skip [
        local arr = {}
        skip_ws()
        if src:sub(pos, pos) == "]" then
            pos = pos + 1
            return arr
        end
        while pos <= len do
            skip_ws()
            local v = parse_value()
            arr[#arr + 1] = v
            skip_ws()
            local ch = src:sub(pos, pos)
            if ch == "," then
                pos = pos + 1
            elseif ch == "]" then
                pos = pos + 1
                return arr
            else
                return nil
            end
        end
        return nil
    end

    local function parse_object()
        pos = pos + 1 -- skip {
        local obj = {}
        skip_ws()
        if src:sub(pos, pos) == "}" then
            pos = pos + 1
            return obj
        end
        while pos <= len do
            skip_ws()
            if src:sub(pos, pos) ~= '"' then
                return nil
            end
            local k = parse_string()
            skip_ws()
            if src:sub(pos, pos) ~= ":" then
                return nil
            end
            pos = pos + 1
            skip_ws()
            obj[k] = parse_value()
            skip_ws()
            local ch = src:sub(pos, pos)
            if ch == "," then
                pos = pos + 1
            elseif ch == "}" then
                pos = pos + 1
                return obj
            else
                return nil
            end
        end
        return nil
    end

    parse_value = function()
        skip_ws()
        local ch = src:sub(pos, pos)
        if ch == '"' then
            return parse_string()
        elseif ch == "{" then
            return parse_object()
        elseif ch == "[" then
            return parse_array()
        elseif src:sub(pos, pos + 3) == "true" then
            pos = pos + 4
            return true
        elseif src:sub(pos, pos + 4) == "false" then
            pos = pos + 5
            return false
        elseif src:sub(pos, pos + 3) == "null" then
            pos = pos + 4
            return nil
        else
            local s, e = src:find("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
            if s then
                pos = e + 1
                return tonumber(src:sub(s, e))
            end
        end
        return nil
    end

    return parse_value()
end

local function data_dirs()
    local dirs = {}
    local raw = os.getenv("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    for dir in raw:gmatch("[^:]+") do
        if not dir:find("/muda/apps", 1, true) then
            dirs[#dirs + 1] = dir
        end
    end
    return dirs
end

local function desktop_exists(desktop_id, dirs)
    local norm = normalize_key(desktop_id)
    if norm == "" then
        return false
    end
    for _, dir in ipairs(dirs) do
        if exists(dir .. "/applications/" .. norm .. ".desktop") then
            return true
        end
    end
    return false
end

local function user_modules_dir()
    local u = os.getenv("MUDA_USER_DIR")
    if u and u ~= "" then
        return u:gsub("/+$", "") .. "/modules"
    end
    local xdg = os.getenv("XDG_CONFIG_HOME")
    if xdg and xdg ~= "" then
        return xdg:gsub("/+$", "") .. "/muda/modules"
    end
    if HOME ~= "" then
        return HOME .. "/.config/muda/modules"
    end
    return ""
end

local function merge_overlay(merged, data)
    if type(data) ~= "table" or data.format ~= 1 or type(data.roles) ~= "table" then
        return
    end
    for rk, src in pairs(data.roles) do
        if type(rk) == "string" and type(src) == "table" then
            local cur = merged[rk] or { name = "", icon = "", desktopIds = {}, wmClasses = {}, preserveOriginal = false }
            if type(src.name) == "string" then
                cur.name = src.name
            end
            if type(src.icon) == "string" then
                cur.icon = src.icon
            end
            if type(src.desktopIds) == "table" then
                cur.desktopIds = src.desktopIds
            end
            if type(src.wmClasses) == "table" then
                cur.wmClasses = src.wmClasses
            end
            if type(src.preserveOriginal) == "boolean" then
                cur.preserveOriginal = src.preserveOriginal
            end
            merged[rk] = cur
        end
    end
end

--- Load a style map (`windows`, `nothing`, ...). Returns a resolver object with
--- `:resolve(app_class)` and `:format_title(app_class, raw_title)`.
function M.load(style, modules_dir, fallback_style)
    local styles = {}
    local function add_style(s)
        if type(s) == "string" and s:match("^[A-Za-z0-9_-]+$") then
            for _, existing in ipairs(styles) do
                if existing == s then
                    return
                end
            end
            styles[#styles + 1] = s
        end
    end
    add_style(fallback_style)
    add_style(style)

    local mdir = (type(modules_dir) == "string" and modules_dir ~= "")
        and modules_dir:gsub("/+$", "")
        or (os.getenv("MUDA_MODULES_ROOT") or "modules"):gsub("/+$", "")
    local udir = user_modules_dir()

    local roles = {}
    for _, st in ipairs(styles) do
        local raw = read_file(mdir .. "/apps/styles/" .. st .. ".json")
        if raw then
            merge_overlay(roles, decode_json(raw))
        end
    end
    if udir ~= "" then
        for _, st in ipairs(styles) do
            local raw = read_file(udir .. "/apps/styles/" .. st .. ".json")
            if raw then
                merge_overlay(roles, decode_json(raw))
            end
        end
    end

    local dirs = data_dirs()
    local by_desktop, by_wm, by_role, winners = {}, {}, {}, {}

    for rk, spec in pairs(roles) do
        by_role[normalize_key(rk)] = rk
        for _, did in ipairs(spec.desktopIds or {}) do
            local k = normalize_key(did)
            if k ~= "" then
                by_desktop[k] = rk
            end
        end
        for _, wc in ipairs(spec.wmClasses or {}) do
            local k = normalize_key(wc)
            if k ~= "" then
                by_wm[k] = rk
            end
        end
        local winner = ""
        for _, did in ipairs(spec.desktopIds or {}) do
            local k = normalize_key(did)
            if k ~= "" then
                if (rk == "settings" and k == "muda-settings") or desktop_exists(k, dirs) then
                    winner = k
                    break
                end
            end
        end
        if winner == "" and spec.desktopIds and spec.desktopIds[1] then
            winner = normalize_key(spec.desktopIds[1])
        end
        winners[rk] = winner
    end

    local resolver = {}

    local function is_primary(rk, spec, norm)
        local winner = winners[rk] or ""
        if winner == "" or norm == normalize_key(rk) or norm == winner or norm == short_stem(winner) then
            return true
        end
        -- Our own programs have the name of their role, as in shell/profiles/services/apps.qml
        if norm:sub(1, 5) == "muda-" then
            return true
        end
        for _, did in ipairs(spec.desktopIds or {}) do
            local d = normalize_key(did)
            if d ~= "" and d ~= winner then
                if norm == d or norm == short_stem(d) then
                    return false
                end
            end
        end
        return true
    end

    function resolver.resolve(app_class)
        local raw = type(app_class) == "string" and app_class:match("^%s*(.-)%s*$") or ""
        local norm = normalize_key(raw)
        local rk = by_desktop[norm] or by_wm[norm] or by_role[norm]
        if rk and roles[rk] then
            local spec = roles[rk]
            if not spec.preserveOriginal and is_primary(rk, spec, norm) then
                local name = (spec.name or ""):match("^%s*(.-)%s*$")
                local icon = (spec.icon or ""):match("^%s*(.-)%s*$")
                if name ~= "" or icon ~= "" then
                    return {
                        role = rk,
                        name = name,
                        icon = icon,
                        overridden = true,
                    }
                end
            end
        end
        return { role = "", name = "", icon = "", overridden = false }
    end

    function resolver.format_title(app_class, raw_title)
        local title = type(raw_title) == "string" and raw_title:match("^%s*(.-)%s*$") or ""
        local id = resolver.resolve(app_class)
        if not id.overridden or id.name == "" then
            return title
        end
        if title == "" then
            return id.name
        end

        local spec = roles[id.role]
        local cands = {}
        local seen = {}
        local function add_cand(s)
            if type(s) == "string" then
                local t = s:match("^%s*(.-)%s*$")
                local lt = t:lower()
                if #lt >= 3 and not seen[lt] then
                    seen[lt] = true
                    cands[#cands + 1] = lt
                end
            end
        end
        add_cand(short_stem(app_class or ""))
        if spec and type(spec.wmClasses) == "table" then
            for _, wc in ipairs(spec.wmClasses) do
                add_cand(short_stem(wc))
            end
        end
        if spec and type(spec.desktopIds) == "table" then
            for _, did in ipairs(spec.desktopIds) do
                add_cand(short_stem(did))
            end
        end

        local lower_title = title:lower()
        local seps = { " — ", " – ", " - " }
        for _, lc in ipairs(cands) do
            if lower_title == lc then
                return id.name
            end
            for _, sep in ipairs(seps) do
                local suffix = sep .. lc
                if #lower_title >= #suffix and lower_title:sub(-#suffix) == suffix then
                    return title:sub(1, #title - #lc) .. id.name
                end
            end
        end
        return title
    end

    return resolver
end

return M
