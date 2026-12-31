local scheme = require("scheme.current")

-- The first of these pointers that is on this computer: Hyprland draws its own logo for one that is not
local function installed_pointer(names)
    local home = os.getenv("HOME") or ""
    for _, name in ipairs(names) do
        for _, dir in ipairs({ home .. "/.local/share/icons/", home .. "/.icons/", "/usr/share/icons/" }) do
            for _, file in ipairs({ "/cursors/left_ptr", "/manifest.hl" }) do
                local found = io.open(dir .. name .. file)
                if found then
                    found:close()
                    return name
                end
            end
        end
    end
    return names[#names]
end

-- What the style wore last (modules/pointer/pointers.py)
local function worn_pointer()
    local state = os.getenv("XDG_STATE_HOME")
    local file = io.open((state and state ~= "" and state or (os.getenv("HOME") or "") .. "/.local/state") .. "/muda/access.json")
    if file then
        local ok, data = pcall(require("utils.json").decode, file:read("a"))
        file:close()
        if ok and type(data) == "table" and tostring(data.pointerTheme or ""):match("^[%w%._%-]+$") and tonumber(data.pointerSize) then
            return installed_pointer({ data.pointerTheme, "breeze_cursors", "Adwaita" }), math.floor(data.pointerSize)
        end
    end
end
local pointer_theme, pointer_size = worn_pointer()

return {
    ------------------
    ---- HYPRLAND ----
    ------------------

    -- Apps (deprecated in favour of config.json)
    terminal                   = "muda app terminal",
    browser                    = "muda app browser",
    editor                     = "muda app editor",
    fileExplorer               = '"${XDG_DATA_HOME:-$HOME/.local/share}/muda/current/modules/files/open"', -- the one way folders open
    audioSettings              = "muda app audio",

    -- Touchpad
    touchpadDisableTyping      = true,
    touchpadScrollFactor       = 0.3,
    gestureFingers             = 3,
    workspaceSwipeFingers      = 4,
    gestureFingersMore         = 4,

    -- Blur
    blurEnabled                = true,
    blurSpecialWs              = false,
    blurPopups                 = true,
    blurInputMethods           = true,
    blurSize                   = 8,
    blurPasses                 = 2,
    blurXray                   = false,

    -- Shadow
    shadowEnabled              = true,
    shadowRange                = 15,
    shadowRenderPower          = 4,
    shadowColour               = "rgba(" .. scheme.inversePrimary .. "10)",

    -- Gaps
    workspaceGaps              = 20,
    windowGapsIn               = 5,
    windowGapsOut              = 10,
    singleWindowGapsOut        = 20,

    -- Window styling
    windowOpacity              = 0.95,
    windowRounding             = 15,
    windowRoundingPower        = 2,
    windowBorderSize           = 1,
    activeWindowBorderColour   = "rgba(" .. scheme.primary .. "e6)",
    inactiveWindowBorderColour = "rgba(" .. scheme.onSurfaceVariant .. "11)",

    -- Misc
    volumeStep                 = 10,
    volumeMax                  = 100,
    cursorTheme                = pointer_theme or installed_pointer({ "Bibata-Modern-Ice", "breeze_cursors", "Adwaita" }),
    cursorSize                 = pointer_size or 24,
    sleepGestureCmd            = "systemctl suspend-then-hibernate",
    specialWsCloseAny          = true,

    ------------------
    ---- KEYBINDS ----
    ------------------

    -- Modifier only, the actual binds will be mod + 0-9. These should be strings and not arrays.
    kbGoToWs                   = "SUPER",
    kbGoToWsGroup              = "CTRL + SUPER",
    kbMoveWinToWs              = "SUPER + ALT",
    kbMoveWinToWsSilent        = "SUPER + SHIFT",
    kbMoveWinToWsGroup         = "CTRL + SUPER + ALT",

    -- All the following binds can be either an array of binds to bind multiple keys, or a single string.

    -- Workspaces
    kbMoveWinToWsSpecial       = { "SUPER + ALT + S", "CTRL + SUPER + SHIFT + Up" },
    kbMoveWinFromWsSpecial     = "CTRL + SUPER + SHIFT + Down",
    kbMoveWinToWsNext          = { "SUPER + ALT + mouse_down", "SUPER + ALT + Page_Down", "CTRL + SUPER + SHIFT + Right" },
    kbMoveWinToWsPrev          = { "SUPER + ALT + mouse_up", "SUPER + ALT + Page_Up", "CTRL + SUPER + SHIFT + Left" },
    kbNextWs                   = { "SUPER + mouse_down", "CTRL + SUPER + Right", "SUPER + Page_Down" },
    kbPrevWs                   = { "SUPER + mouse_up", "CTRL + SUPER + Left", "SUPER + Page_Up" },
    kbNewWs                    = "CTRL + SUPER + D",
    kbCloseWs                  = "CTRL + SUPER + F4",
    kbWsToNextScreen           = "CTRL + SUPER + ALT + Right",
    kbWsToPrevScreen           = "CTRL + SUPER + ALT + Left",
    kbNextWsGroup              = "CTRL + SUPER + mouse_down",
    kbPrevWsGroup              = "CTRL + SUPER + mouse_up",

    -- Window Group
    kbWindowCycleNext          = "ALT + TAB",
    kbWindowCyclePrev          = "SHIFT + ALT + TAB",
    kbWindowGroupCycleNext     = "CTRL + ALT + TAB",
    kbWindowGroupCyclePrev     = "CTRL + SHIFT + ALT + TAB",
    kbUngroup                  = "SUPER + U",
    kbToggleGroup              = "SUPER + Comma",
    kbGroupLockActive          = "SUPER + SHIFT + Comma",

    -- Window Actions
    kbWindowDecreaseWidth      = { "SUPER + Minus", "SUPER + ALT + Left" },
    kbWindowIncreaseWidth      = { "SUPER + Equal", "SUPER + ALT + Right" },
    kbWindowDecreaseHeight     = { "SUPER + SHIFT + Minus", "SUPER + ALT + Up" },
    kbWindowIncreaseHeight     = { "SUPER + SHIFT + Equal", "SUPER + ALT + Down" },

    kbMoveWindow               = "SUPER + Z",
    kbResizeWindow             = "SUPER + X",
    kbCenterWindow             = "CTRL + SUPER + Backslash",
    kbNormalizeWindow          = "CTRL + SUPER + ALT + Backslash",
    kbWindowPip                = "SUPER + ALT + Backslash",
    kbPinWindow                = "CTRL + SUPER + T",
    kbWindowFullscreen         = "SUPER + F",
    kbWindowBorderedFullscreen = "SUPER + ALT + F",
    kbToggleWindowFloating     = "SUPER + ALT + Space",
    kbMinimizeWindow           = "SUPER + H",
    kbRestoreMinimized         = "SUPER + SHIFT + H",
    kbCloseWindow              = "SUPER + Q",

    -- Special workspaces toggles
    kbSpecialWs                = "SUPER + S",
    kbSystemMonitorWs          = "CTRL + SHIFT + Escape",
    kbMusicWs                  = "SUPER + M",
    kbCommunicationWs          = "SUPER + D",
    kbTodoWs                   = "SUPER + R",

    -- Apps
    kbTerminal                 = "SUPER + T",
    kbBrowser                  = "SUPER + W",
    kbEditor                   = "SUPER + C",
    kbFileExplorer             = "SUPER + E",
    kbAudioSettings            = "CTRL + ALT + V",

    -- Utilities
    kbScreenshot               = "Print",
    kbScreenshotRegion         = "SUPER + SHIFT + S",
    kbRecord                   = "CTRL + ALT + R",
    kbRecordSound              = "SUPER + ALT + R",
    kbRecordRegion             = "SUPER + SHIFT + ALT + R",
    kbColorPicker              = "SUPER + SHIFT + C",

    -- Media
    kbMediaToggle              = "CTRL + SUPER + Space",
    kbMediaNext                = "CTRL + SUPER + Equal",
    kbMediaPrev                = "CTRL + SUPER + Minus",
    kbMediaStop                = "CTRL + SUPER + Backspace",
    kbVolumeMute               = "SUPER + SHIFT + M",

    -- Misc
    kbLauncher                 = "SUPER + SUPER_L",
    kbSession                  = "CTRL + ALT + Delete",
    kbSettings                 = "SUPER + I",
    kbShowSidebar              = "SUPER + N",
    kbClearNotifs              = "CTRL + ALT + C",
    kbShowPanels               = "SUPER + K",
    kbLock                     = "SUPER + L",
    kbRestoreLock              = "SUPER + ALT + L",
    kbSleep                    = "SUPER + SHIFT + L",
    kbSharedInputExit          = "CTRL + ALT + SHIFT + Escape",

    -- Clipboard and emoji picker
    kbClipboard                = "SUPER + V",
    kbClipboardDel             = "SUPER + ALT + V",
    kbClipboardPasteLatest     = "CTRL + SHIFT + ALT + V",
    kbEmoji                    = "SUPER + Period",

    -- Keyboard layouts, magnifier and the list of all keys
    kbLayoutNext               = "SUPER + Space",
    kbLayoutPrev               = "SUPER + SHIFT + Space",
    kbMagnifyMore              = "SUPER + KP_Add",
    kbMagnifyLess              = "SUPER + KP_Subtract",
    kbMagnifyOff               = "SUPER + Escape",
    kbProject                  = "SUPER + P",
    kbWallpaper                = "SUPER + SHIFT + W",
    kbShortcuts                = "SUPER + SHIFT + Slash",
}
