local files = require("utils.files")
local vars  = require("variables")

local function pick_qt_platformtheme(exists_fn, plugin_dirs)
    local exists = exists_fn or files.exists
    local dirs = plugin_dirs
    if not dirs then
        dirs = {}
        local extra = os.getenv("QT_PLUGIN_PATH")
        if extra and extra ~= "" then
            for d in extra:gmatch("[^:]+") do
                dirs[#dirs + 1] = d .. "/platformthemes"
            end
        end
        dirs[#dirs + 1] = "/usr/lib/qt6/plugins/platformthemes"
        dirs[#dirs + 1] = "/usr/lib64/qt6/plugins/platformthemes"
        dirs[#dirs + 1] = "/usr/lib/x86_64-linux-gnu/qt6/plugins/platformthemes"
    end

    local candidates = {
        { name = "qtengine", files = { "libqtengine.so", "qtengine.so" } },
        { name = "kde",      files = { "KDEPlasmaPlatformTheme6.so", "KDEPlasmaPlatformTheme.so" } },
        { name = "qt6ct",    files = { "libqt6ct.so" } },
    }
    for _, c in ipairs(candidates) do
        for _, dir in ipairs(dirs) do
            for _, fname in ipairs(c.files) do
                if exists(dir .. "/" .. fname) then
                    return c.name
                end
            end
        end
    end
    return nil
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
local function pick_menu_prefix(exists_fn, config_dirs)
    local exists = exists_fn or files.exists
    local dirs = (config_dirs and config_dirs ~= "") and config_dirs or "/etc/xdg"
    for _, prefix in ipairs({ "", "plasma-", "arch-", "gnome-", "xfce-", "lxqt-", "mate-" }) do
        for dir in dirs:gmatch("[^:]+") do
            if exists(dir .. "/menus/" .. prefix .. "applications.menu") then
                return prefix ~= "" and prefix or nil
            end
        end
    end
    return nil
end

-- Themes
local qt_theme = pick_qt_platformtheme()
if qt_theme then
    hl.env("QT_QPA_PLATFORMTHEME", qt_theme)
end
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("XCURSOR_THEME", vars.cursorTheme)
hl.env("XCURSOR_SIZE", vars.cursorSize)

-- App & theme overlay directories (modules/apps/apply.py)
local data_home = os.getenv("XDG_DATA_HOME")
if not data_home or data_home == "" then
    local home = os.getenv("HOME") or ""
    if home ~= "" then
        data_home = home .. "/.local/share"
    end
end
if data_home and data_home ~= "" then
    local apps_current = data_home .. "/muda/apps/current"
    -- Before the system: the names of the style, then our own programs that every style has
    local own = prepend_xdg_dir(data_home .. "/muda/current/modules/apps/own", os.getenv("XDG_DATA_DIRS"), "/usr/local/share:/usr/share")
    local release = os.getenv("MUDA_RELEASE") or ""
    if files.exists(release .. "/build/plugins/muda-file-portal") then
        own = prepend_xdg_dir(release .. "/plugins/file-dialog/share", own)
    end
    hl.env("XDG_DATA_DIRS", prepend_xdg_dir(apps_current, own, "/usr/local/share:/usr/share"))
    local kde = prepend_xdg_dir(data_home .. "/muda/current/themes", os.getenv("XDG_CONFIG_DIRS"), "/etc/xdg")
    hl.env("XDG_CONFIG_DIRS", prepend_xdg_dir(apps_current .. "/xdg-config", kde, "/etc/xdg"))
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
local function has_wallet()
    local data = os.getenv("XDG_DATA_HOME")
    data = data and data ~= "" and data or (os.getenv("HOME") or "") .. "/.local/share"
    return files.exists(data .. "/kwalletd/kdewallet.kwl")
end
_G.MUDA_KWALLET = (os.getenv("PAM_KWALLET5_LOGIN") or "") ~= "" or has_wallet()
hl.env("XDG_CURRENT_DESKTOP", _G.MUDA_KWALLET and "Hyprland:KDE" or "Hyprland")
if _G.MUDA_KWALLET then hl.env("KDE_SESSION_VERSION", "6") end
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

local menu_prefix = os.getenv("XDG_MENU_PREFIX")
if not menu_prefix or menu_prefix == "" then
    menu_prefix = pick_menu_prefix(nil, os.getenv("XDG_CONFIG_DIRS"))
    if menu_prefix then
        hl.env("XDG_MENU_PREFIX", menu_prefix)
    end
end

-- The one clipboard history (plugins/muda-core, clipboard): gone after logout, for the pickers too
local runtime = os.getenv("XDG_RUNTIME_DIR")
if runtime and runtime ~= "" then
    hl.env("CLIPHIST_DB_PATH", runtime .. "/muda-clipboard/history.db")
end

-- Others
hl.env("_JAVA_AWT_WM_NONREPARENTING", "1")

return {
    pick_qt_platformtheme = pick_qt_platformtheme,
    prepend_xdg_dir = prepend_xdg_dir,
    pick_menu_prefix = pick_menu_prefix,
}
