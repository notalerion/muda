-- Somebody else's config for tests/parts/live-hypr: own look, binds, rules and two plugins, and
-- modules with the same names as ours.
local root = debug.getinfo(1, "S").source:match("^@(.+)/tests/live/foreign/")

hl.monitor({ output = "WAYLAND-1", mode = "1920x1080@60", position = "0x0", scale = 1 })
hl.monitor({ output = "HEADLESS-2", mode = "1920x1200@60", position = "1920x0", scale = 1, transform = 1 })
hl.config({
    general    = { border_size = 3, gaps_in = 7, gaps_out = 13, col = { active_border = "rgb(ff8800)" } },
    decoration = { rounding = 4, inactive_opacity = 0.8, blur = { enabled = false }, shadow = { range = 9 } },
    animations = { enabled = false },
    misc       = { disable_hyprland_logo = true, disable_splash_rendering = true, disable_watchdog_warning = true },
})
assert(require("hyprland.snap").foreign and require("utils.functions").foreign)
hl.bind("SUPER + Q", hl.dsp.window.close())
hl.bind("SUPER + Up", hl.dsp.focus({ direction = "up" }))
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.window_rule({ name = "theirs", match = { class = "^theirs$" }, float = true, size = "600 300", move = "1100 600" })
hl.layer_rule({ name = "theirs", match = { namespace = "^muda-bar$" }, blur = false })
hl.workspace_rule({ workspace = "3", gaps_out = 40 })
hl.plugin.load(root .. "/build/plugins/dynamic-cursors.so")
hl.plugin.load(root .. "/build/nested/minimize-request.so")
