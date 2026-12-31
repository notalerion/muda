local vars = require("variables")

-- The layout of the system, until the user chooses: what the installer or localectl wrote
local function system_layout()
    for _, words in ipairs({
        { "/etc/X11/xorg.conf.d/00-keyboard.conf", '"XkbLayout"%s+"([%w_,-]+)"', '"XkbVariant"%s+"([%w_,-]*)"' },
        { "/etc/vconsole.conf", '\n%s*XKBLAYOUT="?([%w_,-]+)', '\n%s*XKBVARIANT="?([%w_,-]*)' },
    }) do
        local file = io.open(words[1])
        if file then
            local text = "\n" .. file:read("a")
            file:close()
            local layout = text:match(words[2])
            if layout then
                return layout, text:match(words[3]) or ""
            end
        end
    end
    return "us", ""
end

-- Layouts of Settings > Time & language (shell/profiles/services/layouts.py keeps them)
local function layouts()
    local state = os.getenv("XDG_STATE_HOME")
    local file = io.open((state and state ~= "" and state or (os.getenv("HOME") or "") .. "/.local/state") .. "/muda/keyboard.json")
    if not file then
        return system_layout()
    end
    local ok, data = pcall(require("utils.json").decode, file:read("a"))
    file:close()
    local names, variants = {}, {}
    for _, l in ipairs(ok and type(data) == "table" and type(data.layouts) == "table" and data.layouts or {}) do
        local name, variant = tostring(l.layout or ""), tostring(l.variant or "")
        if name:match("^[%w_%-]+$") and variant:match("^[%w_%-]*$") then
            names[#names + 1], variants[#variants + 1] = name, variant
        end
    end
    if #names == 0 then
        return system_layout()
    end
    return table.concat(names, ","), table.concat(variants, ",")
end
local layout, variant = layouts()

-- Aquamarine leaves out the hot spot for drivers without atomic, so the pointer clicks above its tip:
-- https://github.com/hyprwm/aquamarine/blob/v0.16.0/src/backend/drm/impl/Legacy.cpp
local SOFTWARE, AUTOMATIC = 1, 2
local MISPLACED_BY = { nouveau = true, radeon = true }

local function hardware_misplaces_pointer()
    for card = 0, 15 do
        local file = io.open("/sys/class/drm/card" .. card .. "/device/uevent")
        if file then
            local text = file:read("a") or ""
            file:close()
            if MISPLACED_BY[text:match("DRIVER=([%w_%-]+)")] then return true end
        end
    end
    return false
end

hl.config({
    input = {
        kb_layout          = layout,
        kb_variant         = variant,
        numlock_by_default = false,
        repeat_delay       = 250,
        repeat_rate        = 35,
        focus_on_close     = 1,

        touchpad           = {
            natural_scroll       = true,
            disable_while_typing = vars.touchpadDisableTyping,
            scroll_factor        = vars.touchpadScrollFactor,
        },
    },

    binds = {
        scroll_event_delay = 0,
    },

    cursor = {
        hotspot_padding = 1,
        no_hardware_cursors = hardware_misplaces_pointer() and SOFTWARE or AUTOMATIC,
    },
})
