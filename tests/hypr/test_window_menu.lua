-- Tests for hypr/hyprland/window_menu.lua.

local mock_hl = require("mock_hl")

local function run(t)
    t.case("window_menu: asks for the menu of a known window only", function()
        local env = mock_hl.new()
        _G.hl = env.hl
        package.loaded["hyprland.window_menu"] = nil
        local menu = require("hyprland.window_menu")
        env.cursor_pos = { x = 600.7, y = 116 }
        env:add_window({ address = "0xabc123" })

        t.eq(menu.open("0xabc123"), true)
        t.eq(#env.dispatches, 1)
        t.eq(env.dispatches[1].op, "event")
        t.eq(env.dispatches[1].args, "muda-shell>>event>>window.menu 0xabc123,600,116,0")

        for _, bad in ipairs({ "", "abc123", "0xabc123,1", "0xdead", "0xabc123>>x" }) do
            t.eq(menu.open(bad), false, bad)
        end
        t.eq(menu.open(nil), false)
        t.eq(#env.dispatches, 1)
    end)
end

return { run = run }
