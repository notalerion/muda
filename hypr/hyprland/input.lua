local files = require("utils.files")
local vars  = require("variables")

-- The layout of the system, until the user chooses: what the installer or localectl wrote
local function system_layout()
    for _, words in ipairs({
        { "/etc/X11/xorg.conf.d/00-keyboard.conf", '"XkbLayout"%s+"([%w_,-]+)"', '"XkbVariant"%s+"([%w_,-]*)"' },
        { "/etc/vconsole.conf", '\n%s*XKBLAYOUT="?([%w_,-]+)', '\n%s*XKBVARIANT="?([%w_,-]*)' },
    }) do
        local text = "\n" .. (files.text(words[1]) or "")
        local layout = text:match(words[2])
        if layout then
            return layout, text:match(words[3]) or ""
        end
    end
    return "us", ""
end

-- Layouts of Settings > Time & language (shell/profiles/services/layouts.py keeps them)
local function layouts()
    local kept = files.read(files.lasting("keyboard.json")).layouts
    local names, variants = {}, {}
    for _, l in ipairs(type(kept) == "table" and kept or {}) do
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
        local text = files.text("/sys/class/drm/card" .. card .. "/device/uevent") or ""
        if MISPLACED_BY[text:match("DRIVER=([%w_%-]+)")] then return true end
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
