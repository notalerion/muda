local vars = require("variables")

local OUR_WINDOWS = "org.quickshell|muda-(task-manager|services|traffic|store|calculator|notepad|properties|system|disk-management|filetools|photos)"
local IMAGE_VIEWERS = "feh|imv|swappy"

local PERCENT = { float_50_60 = { 50, 60 }, float_60_70 = { 60, 70 }, float_70_80 = { 70, 80 } }

local function sized(tag)
    local width, height = table.unpack(PERCENT[tag])
    return { float = true, center = true, size = ("(monitor_w*%s) (monitor_h*%s)"):format(width / 100, height / 100) }
end

-- A tag, what it does, and whom it is for. floating.lua, execs.lua and utils/functions.lua read the tags
local TAGS = {
    { tag = "opaque", effect = { opaque = true }, class = {
        "foot|equibop",
        OUR_WINDOWS,
        IMAGE_VIEWERS,
        "krita|gimp|inkscape|darktable", -- Image editors
        "resolve|kdenlive|shotcut",      -- Video editors
        "blender|godot",                 -- 3D editors
    } },
    { tag = "float", effect = { float = true }, class = {
        OUR_WINDOWS,
        IMAGE_VIEWERS,
        "yad|zenity",                       -- Dialogs of scripts
        "wev",                              -- Shows keys and buttons
        "org.gnome.FileRoller|file-roller", -- Archives
        "blueman-manager",                  -- Bluetooth
    }, title = {
        "File (Operation|Upload)( Progress)?", -- Progress of file managers
        ".* Properties",
        'Rename ".*"',
    }, match = {
        { class = "steam", title = "Friends List" },
        { class = "com-atlauncher-App", title = "ATLauncher Console" }, -- Minecraft
        { class = "PandoraLauncher", title = "Minecraft Game Output" },
    } },
    { tag = "float_50_60", effect = sized("float_50_60"), class = {
        "nwg-look",              -- Themes of GTK
        "system-config-printer", -- Printers
    } },
    { tag = "float_60_70", effect = sized("float_60_70"), class = {
        "org.pulseaudio.pavucontrol|com.saivert.pwvucontrol", -- Sound
        "yad-icon-browser",
        "muda-file-dialog",
    }, title = {
        "(Select|Open)( a)? (File|Folder)(s)?", -- File dialogs
        "Save As",
        "Library", -- Bookmarks and history of Firefox
    }, match = {
        { class = "gimp", title = "(Save|Export) Image" },
        { class = "blender", title = "Blender File View" },
    } },
    { tag = "float_70_80", effect = sized("float_70_80"), class = { "org.gnome.Settings" } },
    { tag = "game", effect = { opaque = true, immediate = true, idle_inhibit = "always" }, class = {
        "steam_app_[0-9]+",
        "steam_app_default", -- Lutris
        "gamescope",
    } },
    { tag = "muda-keeps-pointer", effect = { confine_pointer = true } },
    { tag = "xwl_popup", effect = {
        no_dim    = true,
        no_shadow = true,
        no_blur   = true,
        opaque    = true,
        rounding  = math.min(10, vars.windowRounding),
    }, match = {
        { xwayland = true, title = "win[0-9]+" },
        { xwayland = true, title = "", class = "", initial_title = "", initial_class = "" },
        { class = "steam", title = "" },
    } },
    { tag = "system_monitor", effect = { workspace = "special:sysmon" }, class = { "btop" } },
    { tag = "music_player", effect = { workspace = "special:music" }, class = {
        "feishin|Supersonic|Plexamp|Spotify|Cider",
        "com.github.th-ch.youtube-music|com-maxrave-simpmusic-MainKt|com.metrolist.desktop", -- YouTube Music
    }, initial_title = {
        "Spotify|Spotify Free", -- Has no class on Wayland
    } },
    { tag = "communication_app", effect = { workspace = "special:communication" }, class = { "discord|equibop|vesktop", "whatsapp" } },
    { tag = "todo_app", effect = { workspace = "special:todo" }, class = { "todoist" } },
}

hl.window_rule({ match = { fullscreen = false }, opacity = vars.windowOpacity .. " override" })

-- Not X11: its menus and tooltips count as windows
hl.window_rule({ match = { float = true, xwayland = false }, center = true })

-- Picture in picture; execs.lua gives it its size
hl.window_rule({
    match             = { title = "Picture(-| )in(-| )[Pp]icture" },
    move              = "(monitor_w*0.98-window_w) (monitor_h*0.97-window_h)",
    pin               = true,
    float             = true,
    keep_aspect_ratio = true,
})

-- Pictures in terminals
hl.window_rule({ match = { class = "ueberzugpp_.*" }, float = true, no_initial_focus = true })

-- Autodesk Fusion in Wine
hl.window_rule({ match = { class = "fusion360.exe", title = "Fusion360|(Marking Menu)" }, no_blur = true })

for _, each in ipairs(TAGS) do
    for _, field in ipairs({ "class", "title", "initial_title" }) do
        for _, pattern in ipairs(each[field] or {}) do
            hl.window_rule({ match = { [field] = pattern }, tag = "+" .. each.tag })
        end
    end
    for _, match in ipairs(each.match or {}) do
        hl.window_rule({ match = match, tag = "+" .. each.tag })
    end
end

-- Hyprland reads rules in their order: what a tag does comes after everything that gives it
for _, each in ipairs(TAGS) do
    each.effect.match = { tag = each.tag }
    hl.window_rule(each.effect)
end

-- Kept by selector: a style with a rule for the same one takes its place, and profiles.lua puts ours back
_G._muda_workspace_rules = {}
for _, selector in ipairs({ "w[tv1]s[false]", "f[1]s[false]" }) do
    local rule = { workspace = selector, gaps_out = vars.singleWindowGapsOut }
    _G._muda_workspace_rules[selector] = rule
    hl.workspace_rule(rule)
end

hl.layer_rule({ match = { namespace = "muda-curtain" }, no_anim = true })                       -- Still picture over a change of style
hl.layer_rule({ match = { namespace = "muda-find-pointer" }, no_anim = true })
hl.layer_rule({ match = { namespace = "^muda-capture-count-.*$" }, no_anim = true })
hl.layer_rule({ match = { namespace = "muda-long-picture" }, no_anim = true })
hl.layer_rule({ match = { namespace = "muda-notice-flash" }, no_anim = true })
hl.layer_rule({ match = { namespace = "muda-widget-glass" }, blur = true, ignore_alpha = 0.2 }) -- Widgets of glass
hl.layer_rule({ match = { namespace = "muda-proto-desktop" }, order = 1 })                      -- Desktop icons, under the widgets: they fill the screen and would take every click
hl.layer_rule({ match = { namespace = "^muda-screen-keyboard(-sign)?$" }, order = -1, above_lock = 2 }) -- Over the lock and the question for a password, and one can press it there
hl.layer_rule({ match = { namespace = "launcher" }, blur = true })                              -- Fuzzel

return { percent = PERCENT }
