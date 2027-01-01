local files = require("utils.files")
local vars  = require("variables")

local QT_THEMES = {
    { "qtengine", "libqtengine.so" }, { "qtengine", "qtengine.so" },
    { "kde", "KDEPlasmaPlatformTheme6.so" }, { "kde", "KDEPlasmaPlatformTheme.so" },
    { "qt6ct", "libqt6ct.so" },
}

local function installed_qt_theme()
    local dirs = (os.getenv("QT_PLUGIN_PATH") or "") .. ":/usr/lib/qt6/plugins:/usr/lib64/qt6/plugins:/usr/lib/x86_64-linux-gnu/qt6/plugins"
    for _, theme in ipairs(QT_THEMES) do
        for dir in dirs:gmatch("[^:]+") do
            if files.exists(dir .. "/platformthemes/" .. theme[2]) then return theme[1] end
        end
    end
end

local function prepend_xdg_dir(prefix, current, default_rest)
    local base = (current and current ~= "") and current or default_rest
    local out = { prefix }
    for entry in base:gmatch("[^:]+") do
        if entry ~= "" and entry ~= prefix then
            out[#out + 1] = entry
        end
    end
    return table.concat(out, ":")
end

-- KDE programs read the list of applications ("Open with") from PREFIXapplications.menu, and only
-- Plasma says which prefix. Without it the list is empty. nil when nothing has to be set
local function installed_menu_prefix(config_dirs)
    for _, prefix in ipairs({ "", "plasma-", "arch-", "gnome-", "xfce-", "lxqt-", "mate-" }) do
        for dir in config_dirs:gmatch("[^:]+") do
            if files.exists(dir .. "/menus/" .. prefix .. "applications.menu") then
                return prefix ~= "" and prefix or nil
            end
        end
    end
end

-- Themes
local qt_theme = installed_qt_theme()
if qt_theme then
    hl.env("QT_QPA_PLATFORMTHEME", qt_theme)
end
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("XCURSOR_THEME", vars.cursorTheme)
hl.env("XCURSOR_SIZE", vars.cursorSize)

-- App & theme overlay directories (modules/apps/apply.py)
do
    local apps_current = files.data("muda/apps/current")
    -- Before the system: the names of the style, then our own programs that every style has
    local own = prepend_xdg_dir(files.data("muda/current/modules/apps/own"), os.getenv("XDG_DATA_DIRS"), "/usr/local/share:/usr/share")
    if files.release and files.exists(files.release .. "/build/plugins/muda-file-portal") then
        own = prepend_xdg_dir(files.release .. "/plugins/file-dialog/share", own)
    end
    own = prepend_xdg_dir(files.data("muda/openers"), own)
    hl.env("XDG_DATA_DIRS", prepend_xdg_dir(apps_current, own, "/usr/local/share:/usr/share"))
    local kde = prepend_xdg_dir(files.data("muda/current/themes"), os.getenv("XDG_CONFIG_DIRS"), "/etc/xdg")
    local spelling = prepend_xdg_dir(files.data("muda/spelling/config"), kde, "/etc/xdg")
    hl.env("XDG_CONFIG_DIRS", prepend_xdg_dir(apps_current .. "/xdg-config", spelling, "/etc/xdg"))
    -- https://github.com/mozilla-firefox/firefox/blob/main/extensions/spellcheck/hunspell/glue/mozHunspell.cpp, LibreOffice reads it too
    hl.env("DICPATH", prepend_xdg_dir(files.data("hunspell"), os.getenv("DICPATH"), "/usr/share/hunspell"))
end

-- Toolkit backends
hl.env("GDK_BACKEND", "wayland,x11")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("SDL_VIDEODRIVER", "wayland,x11,windows")
hl.env("CLUTTER_BACKEND", "wayland")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- XDG specifications
-- The login opened KWallet (pam_kwallet): programs keep their passwords there. Browsers choose where to look
-- by the name of the desktop, and in the wrong place every site is signed out
-- A login without a password (autologin) does not open it, yet the passwords are still there
_G.MUDA_KWALLET = (os.getenv("PAM_KWALLET5_LOGIN") or "") ~= "" or files.exists(files.data("kwalletd/kdewallet.kwl"))
hl.env("XDG_CURRENT_DESKTOP", _G.MUDA_KWALLET and "Hyprland:KDE" or "Hyprland")
if _G.MUDA_KWALLET then hl.env("KDE_SESSION_VERSION", "6") end
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

if (os.getenv("XDG_MENU_PREFIX") or "") == "" then
    local dirs = os.getenv("XDG_CONFIG_DIRS") or ""
    local menu_prefix = installed_menu_prefix(dirs ~= "" and dirs or "/etc/xdg")
    if menu_prefix then hl.env("XDG_MENU_PREFIX", menu_prefix) end
end

-- The one clipboard history (plugins/muda-core, clipboard): gone after logout, for the pickers too
local runtime = os.getenv("XDG_RUNTIME_DIR")
if runtime and runtime ~= "" then
    hl.env("CLIPHIST_DB_PATH", runtime .. "/muda-clipboard/history.db")
end

-- Others
hl.env("_JAVA_AWT_WM_NONREPARENTING", "1")
if (os.getenv("NO_AT_BRIDGE") or "") == "" and not files.exists("/usr/bin/orca") then
    hl.env("NO_AT_BRIDGE", "1")
end
