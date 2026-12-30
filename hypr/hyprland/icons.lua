-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Icon file of a window's app for the title bar. The shell decides (AppIcons.qml and plugins/muda-core)
-- and writes app-icons.json, so the same app has the same picture everywhere. This only reads it.
-- No file yet, or an app that is not in it: no icon.

local M = {}

local cache = {}

local function list_path()
    if _G.MUDA_APP_ICONS then
        return _G.MUDA_APP_ICONS
    end
    local dir = os.getenv("XDG_CACHE_HOME")
    return (dir and dir ~= "" and dir or (os.getenv("HOME") or "") .. "/.cache") .. "/muda/app-icons.json"
end

-- Value of a key in one of the flat tables. The file has about 1 MB, and this runs in the
-- compositor: searching the text takes a millisecond, reading it as JSON much more.
local function value(text, section, key)
    local _, first = text:find('"' .. section .. '": {', 1, true)
    if not first or not key then
        return nil
    end
    local last = text:find("}", first, true) or #text
    local _, stop = text:find('"' .. key:lower() .. '": "', first, true)
    if not stop or stop > last then
        return nil
    end
    return text:match('^[^"\\]+', stop + 1)
end

--- Path of the icon of window class `class`, or nil. `name`: icon that the style gives this app.
function M.find(class, name)
    -- The class comes from the client: only what can be a key
    if type(class) ~= "string" or not class:match("^[%w%._%- ]+$") then
        return nil
    end
    name = type(name) == "string" and name:match("^[%w%._%-]+$") or nil
    local key = class .. "\n" .. (name or "")
    if cache[key] == nil then
        local file = io.open(list_path())
        if not file then
            return nil
        end
        local text = file:read("a")
        file:close()
        cache[key] = value(text, "classes", class) or value(text, "icons", name)
            or value(text, "apps", class) or value(text, "icons", class) or false
    end
    return cache[key] or nil
end

--- Size of the list, nil when there is none: tells whether the shell wrote it again.
function M.size()
    local file = io.open(list_path())
    if not file then
        return nil
    end
    local size = file:seek("end")
    file:close()
    return size
end

--- Read the list again: the style or its icons changed.
function M.reset()
    cache = {}
end

return M
