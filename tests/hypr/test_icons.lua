-- Tests for hypr/hyprland/icons.lua and the names that the windows style gives to apps.

local ROOT = debug.getinfo(1, "S").source:match("^@(.*)tests/hypr/") or "../../"

local function run(t)
    t.case("icons: title bars read the shell's list, the class first", function()
        local path = os.tmpname()
        local file = assert(io.open(path, "w"))
        file:write('{"apps": {"kitty": "/a/x.svg"}, "classes": {"foot": "/c/foot.png"}, "generic": "/g.svg", '
            .. '"icons": {"foot": "/i/foot.png", "utilities-terminal": "/i/term.svg"}, "ids": {}}')
        file:close()
        _G.MUDA_APP_ICONS = path
        package.loaded["hyprland.icons"] = nil
        local icons = require("hyprland.icons")
        t.eq(icons.find("Foot"), "/c/foot.png")
        t.eq(icons.find("kitty", "utilities-terminal"), "/i/term.svg")
        t.eq(icons.find("kitty"), "/a/x.svg")
        t.eq(icons.find("unknown"), nil)
        t.eq(icons.find('x": "'), nil)
        _G.MUDA_APP_ICONS = nil
        package.loaded["hyprland.icons"] = nil
        os.remove(path)
    end)

    t.case("windows style: title bars say Notepad, not KWrite", function()
        local apps = dofile(ROOT .. "modules/apps/identity.lua").load("windows", ROOT .. "modules")
        t.eq(apps.format_title("org.kde.kwrite", "notes.txt — KWrite"), "notes.txt — Notepad")
        t.eq(apps.resolve("kitty").icon, "utilities-terminal")
    end)
end

return { run = run }
