-- SPDX-License-Identifier: GPL-3.0-or-later
-- New: hypr/hyprland.lua is the whole desktop; this shows one page and has no key that opens anything
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })
hl.config({
    misc = {
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        disable_watchdog_warning = true,
        force_default_wallpaper  = 0,
        background_color         = "rgb(000000)",
    },
    ecosystem = { no_update_news = true, no_donation_nag = true },
    input     = { touchpad = { tap_to_click = true } },
})
hl.on("hyprland.start", function()
    hl.exec_cmd("qs -p /usr/local/lib/muda/first-account/shell.qml; hyprctl dispatch 'hl.dsp.exit()'")
end)
