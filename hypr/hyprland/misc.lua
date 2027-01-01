local files  = require("utils.files")
local scheme = require("scheme.current")

local function ground_of_style()
    local kept = files.read(files.lasting("ground.json")).colour
    return type(kept) == "string" and kept:match("^#(%x%x%x%x%x%x)$") or scheme.surface
end

hl.config({
    misc = {
        animate_manual_resizes       = false,
        animate_mouse_windowdragging = false,

        disable_hyprland_logo        = true,
        disable_splash_rendering     = true,
        disable_xdg_env_checks       = true, -- env.lua names KDE too, for the wallet
        force_default_wallpaper      = 0,

        on_focus_under_fullscreen    = 2,
        allow_session_lock_restore   = true,
        middle_click_paste           = false,
        focus_on_activate            = true,
        anr_missed_pings             = 10,
        session_lock_xray            = true,

        mouse_move_enables_dpms      = true,
        key_press_enables_dpms       = true,

        background_color             = "rgb(" .. ground_of_style() .. ")",
    },

    ecosystem = {
        no_update_news  = true,
        no_donation_nag = true,
    },

    debug = {
        error_position = 1
    }
})
