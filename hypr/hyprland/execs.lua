local vars = require("variables")
local fn   = require("utils.functions")

-- The pointer of Settings > Accessibility (shell/profiles/services/access.qml)
local function pointer()
    local state = os.getenv("XDG_STATE_HOME")
    local file = io.open((state and state ~= "" and state or (os.getenv("HOME") or "") .. "/.local/state") .. "/muda/access.json")
    if file then
        local ok, data = pcall(require("utils.json").decode, file:read("a"))
        file:close()
        if ok and type(data) == "table" and tostring(data.pointerTheme or ""):match("^[%w%._%- ]+$") and tonumber(data.pointerSize) then
            return "'" .. data.pointerTheme .. "'", math.floor(data.pointerSize)
        end
    end
    return vars.cursorTheme, vars.cursorSize
end

hl.on("hyprland.start", function()
    -- Keyring and auth
    -- One keyring, never both: they answer to the same name
    if _G.MUDA_KWALLET then
        hl.exec_cmd("/usr/lib/pam_kwallet_init")
    else
        hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")
    end
    -- Our shell shows the password prompt itself or starts an agent (profiles/services/polkit.qml).
    -- One started here would be first, and the prompt of the style would never show
    if (os.getenv("MUDA_RELEASE") or "") == "" then
        hl.exec_cmd("/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1")
    end

    -- A shared mouse that outlived the last session took the empty desktop for a dummy and moves nothing
    hl.exec_cmd("systemctl --user try-restart lan-mouse.service")

    -- The clipboard history belongs to the shell, which can switch it off (profiles/services/clipboard.qml)

    -- Auto delete trash 30 days old
    hl.exec_cmd("trash-empty 30")

    -- Cursors
    local theme, size = pointer()
    hl.exec_cmd("hyprctl setcursor " .. theme .. " " .. size)
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-theme " .. theme)
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-size " .. size)

    -- The night light belongs to the shell, which runs hyprsunset while it is on (profiles/services/system.qml)

    -- Forward bluetooth media commands to MPRIS
    hl.exec_cmd("mpris-proxy")

    -- Start shell
    local release = os.getenv("MUDA_RELEASE")
    if release and release ~= "" then
        hl.exec_cmd("muda shell start")
    else
        hl.exec_cmd("caelestia shell start -d")
    end
end)

-- Resizer listeners
local function apply_resizer_rules(win)
    local match_str = function(pattern, field, exact)
        return function(w)
            return w[field] and string.find(w[field], pattern, 1, exact)
        end
    end
    local match_title = function(pattern, exact) return match_str(pattern, "title", exact) end
    local match_class = function(pattern, exact) return match_str(pattern, "class", exact) end

    local match_tag = function(tag)
        return function(w)
            for _, t in ipairs(w.tags) do
                if t == tag or t == tag .. "*" then
                    return true
                end
            end
            return false
        end
    end

    local float_center = {
        hl.dsp.window.float({ action = "on", window = win }),
        hl.dsp.window.center({ window = win }),
    }
    local pip_actions = fn.move_actions(win) or {}

    -- Bitwarden
    fn.resizer(win, match_class("Bitwarden", true), 20, 54, float_center)                                                -- Native app
    fn.resizer(win, match_title("^Extension: %(Bitwarden Password Manager%) %- Bitwarden", false), 20, 54, float_center) -- Firefox
    fn.resizer(win, match_class("nngceckbapebfimnlniiiahkandclblb", true), 20, 54, float_center)                         -- Chromium

    -- Picture in picture
    fn.resizer(win, match_title("^Picture[- ]in[- ][Pp]icture$", false), 0, 0, pip_actions)

    -- Tags, because window rules are unreliable
    fn.resizer(win, match_tag("float_60_70"), 60, 70, float_center)
    fn.resizer(win, match_tag("float_70_80"), 70, 80, float_center)
    fn.resizer(win, match_tag("float_50_60"), 50, 60, float_center)
end

hl.on("window.class", apply_resizer_rules)
hl.on("window.title", apply_resizer_rules)
hl.on("window.open", apply_resizer_rules)


-- Tag shenanigans, there is no way to only detect when a window's tags change
local lastTags = {}

local function tag_key(tags)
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
    if lastTags[id] == key then
        return
    end
    lastTags[id] = key
    apply_resizer_rules(win)
end)

hl.on("window.close", function(win)
    lastTags[win.stable_id] = nil
end)
