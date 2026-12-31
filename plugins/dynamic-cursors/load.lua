-- Shake to find: the pointer grows while the mouse is shaken. Optional: does nothing
-- unless plugins/dynamic-cursors/build.sh has been run.
local here = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."
local base = here .. "/../../build/plugins/dynamic-cursors"

-- What build.sh noted: commit of the Hyprland it built for, size of the .so
local function built_for()
    local file = io.open(base .. ".built-for", "r")
    if not file then
        return nil
    end
    local commit, size = file:read("l"), file:read("n")
    file:close()
    return commit, size
end

-- The pointer module (modules/pointer) can be switched off and has settings, see docs/MODULES.md
local function env(name)
    local value = os.getenv(name)
    return value ~= "" and value or nil
end
local user_dir = env("MUDA_USER_DIR") or (env("XDG_CONFIG_HOME") or (env("HOME") or "") .. "/.config") .. "/muda"
local function read(name)
    local file = io.open(user_dir .. "/" .. name, "r")
    if not file then
        return nil
    end
    local text = file:read("a")
    file:close()
    return text
end

local function warn(why)
    hl.notification.create({
        text = "Shake to find is off, run plugins/dynamic-cursors/build.sh: " .. why,
        timeout = 5000,
        icon = "warning",
    })
end

-- On unless it was switched off
local modules = read("modules.json") or ""
if (modules:match('"disabled"%s*:%s*(%b{})') or ""):find('"pointer"%s*:%s*true') then
    return
end

local so = io.open(base .. ".so", "rb")
if not so then
    return
end
local size = so:seek("end")
so:close()

-- A plugin built for another Hyprland, or a cut-off file, can crash it, so do not even try. The instance
-- signature starts with the commit of the running Hyprland.
local running = (os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or ""):match("^(%x+)_")
local commit, full_size = built_for()
if not running or running ~= commit or size ~= full_size then
    warn("it is damaged or was built for another Hyprland")
    return
end

local settings = read("pointer.json") or ""
local function setting(name, default)
    return tonumber(settings:match('"' .. name .. '"%s*:%s*([%d.]+)')) or default
end

local ok, err = pcall(function()
    hl.plugin.load(base .. ".so")
    hl.config({ plugin = { dynamic_cursors = {
        mode = "none", -- no tilt, rotate or stretch
        ignore_warps = false,
        shake = {
            threshold = setting("threshold", 4),  -- lower: needs less shaking
            base = setting("base", 4),       -- size at once
            speed = setting("speed", 4),      -- growth per second while shaking goes on
            limit = setting("limit", 8),      -- largest size
            timeout = setting("timeout", 600),  -- ms until it shrinks after the shaking ends
        },
        -- Drawn anew from its lines when it grows (modules/pointer/pointers.py); a pointer without lines grows soft, not in squares.
        -- Programs that bring their own picture get the arrow while it is large
        hyprcursor = { nearest = 0, resolution = 256, fallback = "left_ptr" },
    } } })
end)
if not ok then
    warn(tostring(err))
end
