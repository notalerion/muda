local vars = require("variables")

-- Layouts of Settings > Time & language (shell/profiles/services/layouts.py keeps them)
local function layouts()
    local state = os.getenv("XDG_STATE_HOME")
    local file = io.open((state and state ~= "" and state or (os.getenv("HOME") or "") .. "/.local/state") .. "/muda/keyboard.json")
    if not file then
        return "us", ""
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
        return "us", ""
    end
    return table.concat(names, ","), table.concat(variants, ",")
end
local layout, variant = layouts()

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
    },
})
