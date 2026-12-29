-- Computer b: a German keyboard, one more monitor is added by the sandbox to the right of it
hl.monitor({ output = "WAYLAND-1", mode = "1920x1080@60", position = "0x0", scale = 1 })
hl.monitor({ output = "HEADLESS-2", mode = "1280x720@60", position = "1920x0", scale = 1 })
hl.config({
    input = { kb_layout = "de" },
    misc = { disable_hyprland_logo = true, disable_splash_rendering = true, disable_watchdog_warning = true },
})
