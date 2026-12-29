-- Tests for hypr/utils/functions.lua (logical_size, resize_by_screen, move_actions).

local mock_hl = require("mock_hl")

local function run(t)
    local env = mock_hl.new()
    _G.hl = env.hl

    package.loaded["utils.functions"] = nil
    local fn = require("utils.functions")

    t.case("logical_size: nil and invalid screens return nil", function()
        t.eq(fn.logical_size(nil), nil)
        t.eq(fn.logical_size({}), nil)
        t.eq(fn.logical_size({ mode = { width = 0, height = 1080 } }), nil)
    end)

    t.case("logical_size: unscaled landscape", function()
        local s = fn.logical_size({ mode = { width = 1920, height = 1080 }, scale = 1, transform = 0 })
        t.eq(s.width, 1920)
        t.eq(s.height, 1080)
    end)

    t.case("logical_size: fractional scales", function()
        local s1 = fn.logical_size({ mode = { width = 2560, height = 1440 }, scale = 1.25, transform = 0 })
        t.eq(s1.width, 2048)
        t.eq(s1.height, 1152)

        local s2 = fn.logical_size({ mode = { width = 1920, height = 1080 }, scale = 1.5, transform = 0 })
        t.eq(s2.width, 1280)
        t.eq(s2.height, 720)
    end)

    t.case("logical_size: odd transforms swap axes, even transforms do not", function()
        for _, tr in ipairs({ 0, 2, 4, 6 }) do
            local s = fn.logical_size({ mode = { width = 1920, height = 1200 }, scale = 1, transform = tr })
            t.eq(s.width, 1920, "transform " .. tr .. " width")
            t.eq(s.height, 1200, "transform " .. tr .. " height")
        end

        for _, tr in ipairs({ 1, 3, 5, 7 }) do
            local s = fn.logical_size({ mode = { width = 1920, height = 1200 }, scale = 1, transform = tr })
            t.eq(s.width, 1200, "transform " .. tr .. " width")
            t.eq(s.height, 1920, "transform " .. tr .. " height")
        end
    end)

    t.case("logical_size: rotated and scaled together", function()
        local s = fn.logical_size({ mode = { width = 2560, height = 1440 }, scale = 1.25, transform = 3 })
        t.eq(s.width, 1152)
        t.eq(s.height, 2048)
    end)

    t.case("logical_size: falls back to width/height and scale 1", function()
        local s = fn.logical_size({ width = 1920, height = 1200, scale = 0, transform = 1 })
        t.eq(s.width, 1200)
        t.eq(s.height, 1920)
    end)

    t.case("logical_size: prefers raw width/height over pre-rotated Hyprland 0.57 mode", function()
        local s = fn.logical_size({
            width = 1920,
            height = 1200,
            mode = { width = 1200, height = 1920 },
            scale = 1,
            transform = 1,
        })
        t.eq(s.width, 1200)
        t.eq(s.height, 1920)

        local s2 = fn.logical_size({
            width = 1920,
            height = 1200,
            mode = { width = 1200, height = 1920 },
            scale = 1.25,
            transform = 3,
        })
        t.eq(s2.width, 960)
        t.eq(s2.height, 1536)
    end)

    t.case("resize_by_screen: uses logical size on scaled landscape", function()
        local mon = env:add_monitor({
            name = "DP-1",
            mode = { width = 1920, height = 1080 },
            scale = 1.5,
            transform = 0,
        })
        local res = fn.resize_by_screen(50, 60, mon)
        t.eq(res.x, 640)
        t.eq(res.y, 432)
        t.eq(res.relative, false)
        t.eq(fn.resize_by_screen(0, 0, mon), nil)
    end)

    t.case("resize_by_screen: uses rotated logical size and active monitor default", function()
        local env2 = mock_hl.new()
        _G.hl = env2.hl
        local portrait = env2:add_monitor({
            name = "HDMI-A-1",
            mode = { width = 1920, height = 1200 },
            scale = 1,
            transform = 1,
        })
        env2.active_monitor = portrait

        local res = fn.resize_by_screen(50, 60)
        t.eq(res.x, 600)
        t.eq(res.y, 1152)
    end)

    t.case("move_actions: PiP fits inside scaled monitor logical bounds", function()
        local env3 = mock_hl.new()
        _G.hl = env3.hl
        local mon = env3:add_monitor({
            name = "DP-1",
            x = 100,
            y = 50,
            mode = { width = 1920, height = 1080 },
            scale = 1.5, -- logical 1280x720
            transform = 0,
        })
        local win = env3:add_window({
            monitor = mon,
            size = { x = 1600, y = 900 },
        })

        local actions = fn.move_actions(win)
        t.eq(#actions, 3)
        local resize = actions[1].args
        local move   = actions[2].args

        -- monitor_height = 720 -> target_height = 180, target_width = 320
        t.eq(resize.x, 320)
        t.eq(resize.y, 180)
        -- Must be placed inside logical [100, 1380] x [50, 770]
        t.ok(move.x >= 100 and move.x + resize.x <= 100 + 1280, "PiP x inside logical monitor")
        t.ok(move.y >= 50 and move.y + resize.y <= 50 + 720, "PiP y inside logical monitor")
    end)

    t.case("move_actions: PiP fits inside rotated portrait monitor", function()
        local env4 = mock_hl.new()
        _G.hl = env4.hl
        local mon = env4:add_monitor({
            name = "HDMI-A-1",
            x = 2560,
            y = 0,
            mode = { width = 1920, height = 1200 },
            scale = 1,
            transform = 1, -- logical 1200x1920
        })
        local win = env4:add_window({
            monitor = mon,
            size = { x = 1280, y = 720 },
        })

        local actions = fn.move_actions(win)
        t.eq(#actions, 3)
        local resize = actions[1].args
        local move   = actions[2].args

        -- monitor_height = 1920 -> target_height = 480, target_width = 853
        t.eq(resize.y, 480)
        t.eq(resize.x, 853)
        t.ok(move.x >= 2560 and move.x + resize.x <= 2560 + 1200, "PiP x inside portrait logical monitor")
        t.ok(move.y >= 0 and move.y + resize.y <= 1920, "PiP y inside portrait logical monitor")
    end)
end

return { run = run }
