local vars = require("variables")
local fn   = require("utils.functions")
local percent = require("hyprland.rules").percent

hl.on("hyprland.start", function()
    -- Keyring and auth
    -- One keyring, never both: they answer to the same name
    if _G.MUDA_KWALLET then
        hl.exec_cmd("/usr/lib/pam_kwallet_init")
    else
        hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")
    end
    -- The shell next: every program below takes a share of the seconds until it shows
    local release = os.getenv("MUDA_RELEASE")
    if release and release ~= "" then
        hl.exec_cmd("'" .. release:gsub("'", "'\\''") .. "/plugins/file-dialog/register'")
        hl.exec_cmd("muda shell start")
    else
        hl.exec_cmd("caelestia shell start -d")
    end

    -- Our shell shows the password prompt itself or starts an agent (profiles/services/polkit.qml).
    -- One started here would be first, and the prompt of the style would never show
    if (os.getenv("MUDA_RELEASE") or "") == "" then
        hl.exec_cmd("/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1")
    end

    -- A second disk that is locked alone asks for its password (os/installer/open)
    hl.exec_cmd("test ! -S /run/muda-data.sock || systemctl -q is-active muda-data.target || MUDA_AFTER_WELCOME=1 exec qs -p /usr/lib/muda/current/os/installer/open")

    -- A shared mouse that outlived the last session took the empty desktop for a dummy and moves nothing
    hl.exec_cmd("systemctl --user try-restart lan-mouse.service")

    -- The clipboard history belongs to the shell, which can switch it off (profiles/services/clipboard.qml)

    -- Auto delete trash 30 days old, once the desktop stands: it reads the whole trash
    hl.exec_cmd("sleep 60; exec nice trash-empty 30")

    -- Cursors
    local theme, size = vars.cursorTheme, vars.cursorSize
    hl.exec_cmd("hyprctl setcursor " .. theme .. " " .. size)
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-theme " .. theme)
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-size " .. size)

    -- The night light belongs to the shell, which runs hyprsunset while it is on (profiles/services/system.qml)

    -- Forward bluetooth media commands to MPRIS
    hl.exec_cmd("mpris-proxy")
end)

-- Not after a crash: this start did not fail (bin/muda, safe loading)
hl.on("hyprland.shutdown", function()
    if (os.getenv("MUDA_RELEASE") or "") ~= "" then os.execute("muda ended") end
end)

-- Resizer listeners. They run at every new title of every window: nothing is built before a rule fits

local function apply_resizer_rules(win)
    if not win then return end
    local function float_center(w, h)
        fn.resizer(win, w, h, {
            hl.dsp.window.float({ action = "on", window = win }),
            hl.dsp.window.center({ window = win }),
        })
    end
    local title, class = win.title or "", win.class or ""

    -- Bitwarden
    if class:find("Bitwarden", 1, true)                                                -- Native app
        or title:find("^Extension: %(Bitwarden Password Manager%) %- Bitwarden")       -- Firefox
        or class:find("nngceckbapebfimnlniiiahkandclblb", 1, true) then                -- Chromium
        float_center(20, 54)
    end

    -- Picture in picture
    if title:find("^Picture[- ]in[- ][Pp]icture$") then
        fn.resizer(win, 0, 0, fn.move_actions(win) or {})
    end

    -- Hyprland applies size and place of a rule only when a window opens, a title may come later
    for _, tag in ipairs(win.tags or {}) do
        local size = percent[(tag:gsub("%*$", ""))]
        if size then float_center(size[1], size[2]) end
    end
end

hl.on("window.class", apply_resizer_rules)
hl.on("window.title", apply_resizer_rules)
hl.on("window.open", apply_resizer_rules)


-- Tag shenanigans, there is no way to only detect when a window's tags change
local lastTags = {}

local function tag_key(tags)
    if #tags == 0 then return "" end
    local copy = {}
    for _, tag in ipairs(tags) do
        copy[#copy + 1] = tag:gsub("%*$", "")
    end
    table.sort(copy)
    return table.concat(copy, "\0")
end

hl.on("window.update_rules", function(win)
    local id = win.stable_id
    local key = tag_key(win.tags)
    if (lastTags[id] or "") == key then
        return
    end
    lastTags[id] = key
    apply_resizer_rules(win)
end)

hl.on("window.close", function(win)
    lastTags[win.stable_id] = nil
end)
