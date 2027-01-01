local vars     = require("variables")
local fn       = require("utils.functions")
local files    = require("utils.files")
local minimize = require("hyprland.minimize")
local floating = require("hyprland.floating")
local desktops = require("hyprland.desktops")
local keymap   = require("hyprland.keymap")
local tools    = require("hyprland.tools")
local full_screen = require("hyprland.full_screen")
local all_keys = require("hyprland.all_keys")


-- Flags
local locked           = { locked = true }
local mouse            = { mouse = true }
local release          = { release = true }
local repeating        = { repeating = true }
local always           = { locked = true, dont_inhibit = true }
local always_repeating = { locked = true, dont_inhibit = true, repeating = true }

local function normalise_keybind(key)
    return key:gsub("%s+", ""):lower()
end

local function valid_keybind(key)
    return type(key) == "string" and key:match("%S") ~= nil
end

local function repeating_unless_mouse(key)
    return not normalise_keybind(key):find("mouse", 1, true) and repeating or nil
end

local function flatten_keybinds(keybinds, keys)
    keys = keys or {}

    if type(keybinds) == "table" then
        for _, keybind in pairs(keybinds) do
            flatten_keybinds(keybind, keys)
        end
    elseif valid_keybind(keybinds) then
        keys[#keys + 1] = keybinds
    end

    return keys
end

-- All binds of this file, so that a style can take over a key and give it back (profiles.lua)
local own_binds = {}
_G._muda_keybinds = own_binds

-- Lines of the shortcuts panel (Super + Shift + /), by name in variables.lua
local ABOUT = {
    kbNewWs = "Desktops|New desktop", kbCloseWs = "Desktops|Close this desktop",
    kbNextWs = "Desktops|Desktop at the right", kbPrevWs = "Desktops|Desktop at the left",
    kbMoveWinToWsNext = "Desktops|Window to the next desktop", kbMoveWinToWsPrev = "Desktops|Window to the previous desktop",
    kbSpecialWs = "Desktops|Special desktop", kbMusicWs = "Desktops|Music", kbCommunicationWs = "Desktops|Chat", kbTodoWs = "Desktops|To do",
    kbWindowCycleNext = "Windows|Next window", kbWindowCyclePrev = "Windows|Previous window",
    kbToggleGroup = "Windows|Group windows", kbUngroup = "Windows|Out of the group",
    kbCenterWindow = "Windows|Center the window", kbWindowPip = "Windows|Picture in picture", kbPinWindow = "Windows|Keep on all desktops",
    kbWindowFullscreen = "Windows|Full screen", kbWindowBorderedFullscreen = "Windows|Maximize", kbToggleWindowFloating = "Windows|Float or tile",
    kbMinimizeWindow = "Windows|Minimize", kbRestoreMinimized = "Windows|Bring the last minimized window back", kbCloseWindow = "Windows|Close the window",
    kbTerminal = "Programs|Terminal", kbBrowser = "Programs|Browser", kbEditor = "Programs|Editor", kbFileExplorer = "Programs|Files",
    kbSystemMonitorWs = "System|Task manager", kbAudioSettings = "System|Sound settings", kbLauncher = "System|Start",
    kbSettings = "System|Settings", kbSession = "System|Lock, sign out, shut down", kbShowSidebar = "System|Notifications", kbClearNotifs = "System|Clear notifications", kbShowPanels = "System|Show all panels",
    kbLock = "System|Lock", kbSleep = "System|Sleep", kbScreenshot = "System|Screenshot", kbScreenshotRegion = "System|Screenshot of a part of the screen",
    kbRecord = "System|Record the screen", kbRecordSound = "System|Record the screen with sound", kbRecordRegion = "System|Record a part of the screen",
    kbColorPicker = "System|Pick a colour", kbVolumeMute = "Media|Mute", kbMediaToggle = "Media|Play or pause", kbMediaNext = "Media|Next track", kbMediaPrev = "Media|Previous track", kbMediaStop = "Media|Stop",
    kbClipboard = "Text|Clipboard history", kbClipboardPasteLatest = "Text|Paste the newest copy as text", kbEmoji = "Text|Emoji, symbols and kaomoji",
    kbLayoutNext = "Text|Next keyboard layout", kbLayoutPrev = "Text|Previous keyboard layout",
    kbProject = "System|Choose the screens", kbWallpaper = "System|Choose the wallpaper", kbShortcuts = "System|All shortcuts",
    kbMagnifyMore = "Accessibility|Magnifier: larger", kbMagnifyLess = "Accessibility|Magnifier: smaller", kbMagnifyOff = "Accessibility|Magnifier: off",
}
local about = {}
for name, text in pairs(ABOUT) do
    if vars[name] ~= nil then about[vars[name]] = text end
end

local function create_bind(keybinds, action, flags, text)
    text = text or keybinds and about[keybinds]
    local get_flags = type(flags) == "function" and flags or function()
        return flags
    end

    for _, key in ipairs(flatten_keybinds(keybinds)) do
        own_binds[#own_binds + 1] = { key = key, bind = keymap.bind(key, action, get_flags(key), text or about[key]) }
    end
end

local function extend_keybind(base, suffix)
    return valid_keybind(base) and base .. " + " .. suffix or nil
end

-- Launcher
local launcher_default = normalise_keybind("SUPER + SUPER_L")
for _, key in ipairs(flatten_keybinds(vars.kbLauncher)) do
    create_bind(
        key,
        function()
            local is_tap = normalise_keybind(keymap.key_now(key)):match("^super%+super_[lr]$")
            hl.dispatch(hl.dsp.global(is_tap and "caelestia:launcher" or "caelestia:launcherMeant"))
        end,
        normalise_keybind(key) == launcher_default and release or nil,
        about[vars.kbLauncher]
    )
end

-- Misc
create_bind(vars.kbSession, hl.dsp.global("caelestia:session"))
create_bind(vars.kbSettings, hl.dsp.global("caelestia:nexus"))
create_bind(vars.kbShowSidebar, hl.dsp.global("caelestia:sidebar"))
create_bind(vars.kbClearNotifs, hl.dsp.global("caelestia:clearNotifs"), locked)
create_bind(vars.kbShowPanels, hl.dsp.global("caelestia:showall"))
create_bind(vars.kbLock, hl.dsp.global("caelestia:lock"), { dont_inhibit = true })

local function shell_cmd(action)
    if files.release then
        return "muda shell " .. action
    end
    return "caelestia shell " .. action .. (action == "stop" and "" or " -d")
end

-- Restore lock
create_bind(vars.kbRestoreLock, function()
    hl.dispatch(hl.dsp.exec_cmd(shell_cmd("start")))
    hl.dispatch(hl.dsp.global("caelestia:lock"))
end, always)

-- Escape from a misbehaving custom lock surface to the built-in lock screen.
-- Wrapped in a Lua function so Hyprland's non_consuming pass-through delivers
-- Ctrl+Shift+Escape to unlocked apps without losing focus when the shell is off.
create_bind("CTRL + SHIFT + Escape", function()
    hl.dispatch(hl.dsp.global("caelestia:lockFallback"))
end, { locked = true, dont_inhibit = true, non_consuming = true })

-- Kill/restart
create_bind("CTRL + SUPER + SHIFT + R", hl.dsp.exec_cmd(shell_cmd("stop")), release)
create_bind("CTRL + SUPER + ALT + R", hl.dsp.exec_cmd(shell_cmd("restart")), release)

for i = 1, 10 do
    local key = i % 10 -- 10 maps to key 0
    local far = (i - 1) * 10 + 1 -- first desktop of the group of ten
    create_bind(extend_keybind(vars.kbGoToWs, key), function() desktops.focus(i) end, nil, "Desktops|Desktop " .. i)
    create_bind(extend_keybind(vars.kbMoveWinToWs, key), function() desktops.move(i, { follow = true }) end)
    create_bind(extend_keybind(vars.kbGoToWsGroup, key), function() desktops.focus(far) end)
    create_bind(extend_keybind(vars.kbMoveWinToWsGroup, key), function() desktops.move(far, { follow = true }) end)
    create_bind(extend_keybind(vars.kbMoveWinToWsSilent, key), function() desktops.move(i) end, nil, "Desktops|Window to desktop " .. i)
end

-- Go to workspace -1/+1
create_bind(vars.kbPrevWs, function() desktops.step(-1) end, repeating_unless_mouse)
create_bind(vars.kbNextWs, function() desktops.step(1) end, repeating_unless_mouse)
create_bind(vars.kbNewWs, function() desktops.new() end)
create_bind(vars.kbCloseWs, function() desktops.close() end)
create_bind(vars.kbWsToNextScreen, function() desktops.send(nil, 1) end)
create_bind(vars.kbWsToPrevScreen, function() desktops.send(nil, -1) end)

-- Go to workspace group -1/+1
create_bind(vars.kbPrevWsGroup, function() desktops.step(-10) end, repeating_unless_mouse)
create_bind(vars.kbNextWsGroup, function() desktops.step(10) end, repeating_unless_mouse)

-- Move window to workspace -1/+1
create_bind(vars.kbMoveWinToWsNext, function() desktops.move("+1", { follow = true }) end, repeating_unless_mouse)
create_bind(vars.kbMoveWinToWsPrev, function() desktops.move("-1", { follow = true }) end, repeating_unless_mouse)

-- Move window to/from special workspace
create_bind(vars.kbMoveWinToWsSpecial, hl.dsp.window.move({ workspace = "special:special" }))
create_bind(vars.kbMoveWinFromWsSpecial, hl.dsp.window.move({ workspace = "e+0" }))

-- Window groups
create_bind(vars.kbWindowCycleNext, hl.dsp.window.cycle_next(), repeating)
create_bind(vars.kbWindowCyclePrev, hl.dsp.window.cycle_next({ next = false }), repeating)
create_bind(vars.kbWindowGroupCycleNext, hl.dsp.group.next(), repeating)
create_bind(vars.kbWindowGroupCyclePrev, hl.dsp.group.prev(), repeating)
create_bind(vars.kbToggleGroup, hl.dsp.group.toggle())
create_bind(vars.kbUngroup, hl.dsp.window.move({ out_of_group = true }))
create_bind(vars.kbGroupLockActive, hl.dsp.group.lock())

-- Window actions
for _, dir in ipairs({ "left", "right", "up", "down" }) do
    create_bind("SUPER + " .. dir, hl.dsp.focus({ direction = dir }))
    create_bind("SUPER + SHIFT + " .. dir, hl.dsp.window.move({ direction = dir }))
end

create_bind(vars.kbWindowDecreaseWidth, fn.resize_active_window(-10, 0), repeating)
create_bind(vars.kbWindowIncreaseWidth, fn.resize_active_window(10, 0), repeating)
create_bind(vars.kbWindowDecreaseHeight, fn.resize_active_window(0, -10), repeating)
create_bind(vars.kbWindowIncreaseHeight, fn.resize_active_window(0, 10), repeating)

create_bind("SUPER + mouse:272", hl.dsp.window.drag(), mouse)
create_bind(vars.kbMoveWindow, hl.dsp.window.drag(), mouse)
create_bind({ vars.kbResizeWindow, "SUPER + mouse:273" }, hl.dsp.window.resize(), mouse)
create_bind(vars.kbCenterWindow, hl.dsp.window.center())
create_bind(vars.kbNormalizeWindow, function()
    hl.dispatch(hl.dsp.window.resize(fn.resize_by_screen(55, 70)))
    hl.dispatch(hl.dsp.window.center())
end)
create_bind(vars.kbWindowPip, function()
    local a = hl.get_active_window()
    if a then
        local pip = fn.move_actions(a) or {}
        if not a.floating then table.insert(pip, 1, hl.dsp.window.float()) end
        table.insert(pip, hl.dsp.window.pin({ action = "on", window = "address:" .. a.address }))

        for _, x in ipairs(pip) do
            hl.dispatch(x)
        end
    end
end)
create_bind(vars.kbPinWindow, hl.dsp.window.pin())
create_bind(vars.kbWindowFullscreen, function() full_screen.toggle() end)
create_bind(vars.kbWindowBorderedFullscreen, hl.dsp.window.fullscreen({ mode = "maximized" }))
create_bind(vars.kbToggleWindowFloating, function() floating.toggle() end)
create_bind(vars.kbMinimizeWindow, function()
    minimize.minimize()
end)
create_bind(vars.kbRestoreMinimized, function()
    minimize.restore_last()
end)
create_bind(vars.kbCloseWindow, hl.dsp.window.close())

-- Special workspace toggles
create_bind(vars.kbSpecialWs, fn.toggle("specialws"))
local toggle_sysmon = fn.toggle("sysmon")
create_bind(vars.kbSystemMonitorWs, function()
    local open = files.modules .. "/task-manager/open"
    if files.exists(open) then
        hl.dispatch(hl.dsp.exec_cmd("'" .. open .. "'"))
    else
        toggle_sysmon()
    end
end)
create_bind(vars.kbMusicWs, fn.toggle("music"))
create_bind(vars.kbCommunicationWs, fn.toggle("communication"))
create_bind(vars.kbTodoWs, fn.toggle("todo"))

-- Apps
create_bind(vars.kbTerminal, hl.dsp.exec_cmd(vars.terminal))
create_bind("SUPER + Return", hl.dsp.exec_cmd(vars.terminal)) -- in every style: Windows takes SUPER + T for the taskbar
create_bind(vars.kbBrowser, hl.dsp.exec_cmd(vars.browser))
create_bind(vars.kbEditor, hl.dsp.exec_cmd(vars.editor))
create_bind(vars.kbFileExplorer, hl.dsp.exec_cmd(vars.fileExplorer))
create_bind(vars.kbAudioSettings, hl.dsp.exec_cmd(vars.audioSettings))

-- Utilities, done by the shell (shell/profiles/CaptureHost.qml)
local function capture(mode)
    return hl.dsp.event("muda-shell>>capture>>" .. mode)
end
create_bind(vars.kbScreenshot, capture("screen"), locked)
create_bind(vars.kbScreenshotRegion, capture("region"))
create_bind(vars.kbRecord, capture("record"))
create_bind(vars.kbRecordSound, capture("record-sound"))
create_bind(vars.kbRecordRegion, capture("record-region"))
create_bind(vars.kbColorPicker, capture("color"))

-- Brightness
create_bind("XF86MonBrightnessUp", hl.dsp.global("caelestia:brightnessUp"), always)
create_bind("XF86MonBrightnessDown", hl.dsp.global("caelestia:brightnessDown"), always)

-- Media
create_bind({ vars.kbMediaToggle, "XF86AudioPlay", "XF86AudioPause" }, hl.dsp.global("caelestia:mediaToggle"), locked)
create_bind({ vars.kbMediaNext, "XF86AudioNext" }, hl.dsp.global("caelestia:mediaNext"), locked)
create_bind({ vars.kbMediaPrev, "XF86AudioPrev" }, hl.dsp.global("caelestia:mediaPrev"), locked)
create_bind({ vars.kbMediaStop, "XF86AudioStop" }, hl.dsp.global("caelestia:mediaStop"), locked)

-- Volume
local function loudest()
    local own = vars.volumeMax / 100
    return own ~= 1 and own or _G._muda_loudest or 1
end

local function on_each_output(template)
    return function()
        local command = template:gsub("LOUDEST", tostring(loudest()))
        local commands = { "wpctl set-mute @DEFAULT_AUDIO_SINK@ 0", (command:gsub("OUTPUT", "@DEFAULT_AUDIO_SINK@")) }
        for _, id in ipairs(_G._muda_outputs_alongside or {}) do
            commands[#commands + 1] = (command:gsub("OUTPUT", string.format("%d", id)))
        end
        hl.dispatch(hl.dsp.exec_cmd(table.concat(commands, "; ")))
    end
end

create_bind({ vars.kbVolumeMute, "XF86AudioMute" }, hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), always)
create_bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), always)
create_bind(
    "XF86AudioRaiseVolume",
    on_each_output("wpctl set-volume -l LOUDEST OUTPUT " .. vars.volumeStep .. "%+"),
    always_repeating
)
create_bind(
    "XF86AudioLowerVolume",
    on_each_output("wpctl set-volume OUTPUT " .. vars.volumeStep .. "%-"),
    always_repeating
)

-- Sleep
create_bind(vars.kbSleep, hl.dsp.exec_cmd(vars.sleepGestureCmd), always)
keymap.bind_keyless("screen-off", hl.dsp.global("caelestia:screenOff"), always, "System|Screen off")
keymap.bind_keyless("hold-to-talk", hl.dsp.global("caelestia:holdToTalk"), nil, "System|Open the muted microphone while held")
keymap.bind_keyless("fetch-windows", function() require("hyprland.fetch").press() end, nil, "Windows|Bring all windows here, again: put them back")
keymap.bind_keyless("reopen-closed", hl.dsp.event("muda-reopen"), nil, "Windows|Open the last closed window")
-- The shell does what the settings say; without it logind acts on these buttons itself
create_bind("XF86PowerOff", hl.dsp.global("caelestia:powerButton"), always)
create_bind({ "XF86Sleep", "XF86Suspend" }, hl.dsp.global("caelestia:sleepButton"), always)

-- Clipboard and emoji picker
create_bind(vars.kbClipboard, hl.dsp.event("muda-shell>>toggle>>clipboard"))
create_bind(vars.kbClipboardDel, hl.dsp.event("muda-shell>>toggle>>clipboard"))
create_bind(vars.kbEmoji, hl.dsp.event("muda-shell>>toggle>>emoji"))
create_bind(vars.kbLayoutNext, hl.dsp.event("muda-shell>>event>>layouts.next"))
create_bind(vars.kbLayoutPrev, hl.dsp.event("muda-shell>>event>>layouts.prev"))
local function is_own(key)
    if keymap.given(key) then return true end
    for name, value in pairs(vars) do
        if name ~= "kbProject" and name:match("^kb") then
            for _, other in ipairs(flatten_keybinds(value)) do
                if keymap.id(other) == keymap.id(key) then return true end
            end
        end
    end
    return false
end
for _, key in ipairs(flatten_keybinds(vars.kbProject)) do
    if not is_own(key) then
        create_bind(key, hl.dsp.event("muda-shell>>event>>project.next"), nil, ABOUT.kbProject)
    end
end
create_bind(vars.kbWallpaper, hl.dsp.event("muda-shell>>toggle>>wallpaper"))
create_bind(vars.kbShortcuts, hl.dsp.event("muda-shell>>toggle>>shortcuts"))
create_bind(vars.kbMagnifyMore, function() tools.magnify(1) end, repeating)
create_bind(vars.kbMagnifyLess, function() tools.magnify(-1) end, repeating)
create_bind(vars.kbMagnifyOff, function() tools.magnify(0) end)
create_bind("CTRL + SUPER + M", function() require("hyprland.pointer_keys").toggle() end, nil, "Accessibility|Move the pointer with keys: on and off")
create_bind("SUPER + SHIFT + G", hl.dsp.event("muda-shell>>event>>games.numbers"), nil, "System|Numbers over a game: show and hide")
create_bind("CTRL + SUPER + Escape", all_keys.nobody_took_it, nil, all_keys.LEAD_OUT)
create_bind("CTRL + SUPER + Escape", all_keys.lead_out_or_back, { dont_inhibit = true }, all_keys.LEAD_OUT)
create_bind(vars.kbClipboardPasteLatest, hl.dsp.event("muda-shell>>event>>clipboard.words"))

-- Shared input submap: suppresses local shortcuts while input is captured by a
-- peer, leaving only the emergency exit bind to return to the default submap.
if hl.define_submap then
    hl.define_submap("sharedinput", function()
        create_bind(vars.kbSharedInputExit, hl.dsp.submap("reset"), locked)
    end)
end

-- Testing
create_bind(
    "SUPER + ALT + F12",
    hl.dsp.exec_cmd(
        "notify-send -u low -i dialog-information 'Test notification' " ..
        [["Here's a really long message to test truncation and wrapping\nYou can middle click or flick this notification to dismiss it!"]] ..
        " -a Muda -A 'Test1=I got it!' -A 'Test2=Another action'"
    )
)

-- Special keys of keyboards, each with a job the user chose (modules/device-keys). Without it all stays as above
local special_keys = files.modules .. "/device-keys/keys.lua"
if files.exists(special_keys) then
    local ok, trouble = pcall(dofile, special_keys)
    if not ok then
        print("device-keys: " .. tostring(trouble))
    end
end
