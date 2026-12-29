-- SPDX-License-Identifier: GPL-3.0-or-later
-- Unit tests for hypr/hyprland/snap.lua (M1).

local mock_hl = require("mock_hl")

local function with_fresh_snap(fn)
    local tmp_min = os.tmpname()
    os.remove(tmp_min)
    _G.MUDA_MINIMIZE_STATE = tmp_min

    local env = mock_hl.new()
    -- Augment mock_hl with hl.timer and hl.dsp.event used by snap.lua
    env.timers = {}
    env.events = {}
    env.hl.timer = function(cb, opts)
        local timer = {
            cb      = cb,
            opts    = opts,
            enabled = true,
        }
        function timer:set_enabled(on)
            self.enabled = on and true or false
        end
        function timer:is_enabled()
            return self.enabled
        end
        env.timers[#env.timers + 1] = timer
        return timer
    end
    env.hl.dsp.event = function(payload)
        return { op = "event", args = { payload = payload } }
    end
    local orig_dispatch = env.hl.dispatch
    env.hl.dispatch = function(action)
        if type(action) == "table" and action.op == "event" then
            env.events[#env.events + 1] = action.args.payload
        end
        return orig_dispatch(action)
    end

    _G.hl = env.hl

    package.loaded["utils.functions"]   = nil
    package.loaded["hyprland.minimize"] = nil
    package.loaded["hyprland.snap"]     = nil

    local snap = require("hyprland.snap")
    snap._reset_for_test()

    local ok, err = pcall(fn, env, snap)

    snap._reset_for_test()
    os.remove(tmp_min)
    os.remove(tmp_min .. ".tmp")
    _G.MUDA_MINIMIZE_STATE = nil

    if not ok then
        error(err, 0)
    end
end

local function assert_inside(t, r, area, label)
    t.ok(r ~= nil, (label or "rect") .. " must not be nil")
    t.ok(r.x >= area.x, (label or "rect") .. ": x < area.x")
    t.ok(r.y >= area.y, (label or "rect") .. ": y < area.y")
    t.ok(r.x + r.w <= area.x + area.w, (label or "rect") .. ": right > area right")
    t.ok(r.y + r.h <= area.y + area.h, (label or "rect") .. ": bottom > area bottom")
end

local function run(t)
    t.case("snap: usable_area handles rotated + mixed-scale monitors, taskbar reserved, and hyprbars inset", function()
        with_fresh_snap(function(env, snap)
            -- Mixed-scale landscape monitor: 2880x1800 @ 1.5x -> 1920x1200, bottom taskbar 48px
            local m1 = env:add_monitor({
                name = "DP-1", x = 0, y = 0, width = 2880, height = 1800,
                scale = 1.5, transform = 0, reserved = { 0, 0, 0, 48 },
            })
            -- Rotated portrait monitor with real Hyprland 0.57.2 shape:
            -- mon.width/height are raw (1920x1080), mon.mode is ALREADY rotated (1080x1920)
            local m2 = env:add_monitor({
                name = "HDMI-A-1", x = 1920, y = 0, width = 1920, height = 1080,
                mode = { width = 1080, height = 1920 },
                scale = 1.0, transform = 1, reserved = { left = 0, top = 0, right = 0, bottom = 48 },
            })

            local a1 = snap.usable_area(m1, 4, 0)
            t.eq(a1.x, 4)
            t.eq(a1.y, 4)
            t.eq(a1.w, 1912)
            t.eq(a1.h, 1144) -- 1200 - 48 - 8

            local a2 = snap.usable_area(m2, 4, 30)
            t.eq(a2.x, 1924)
            t.eq(a2.y, 34) -- 4 + 30 hyprbars inset
            t.eq(a2.w, 1072) -- 1080 - 8
            t.eq(a2.h, 1834) -- 1920 - 48 - 8 - 30

            -- Without hyprbars loaded, titlebar_inset_for is always 0
            local ssd = env:add_window({ class = "foot", floating = true })
            local csd = env:add_window({ class = "firefox", floating = true })
            t.eq(snap.titlebar_inset_for(ssd), 0)
            t.eq(snap.titlebar_inset_for(csd), 0)

            -- With hyprbars loaded, SSD gets bar_height inset, CSD gets 0
            env.loaded_plugins[#env.loaded_plugins + 1] = { name = "hyprbars" }
            env.hl.config({ plugin = { hyprbars = { bar_height = 30 } } })
            t.eq(snap.titlebar_inset_for(ssd), 30)
            t.eq(snap.titlebar_inset_for(csd), 0)
        end)
    end)

    t.case("snap: all standard and layout-picker zones fit strictly within monitor usable area", function()
        with_fresh_snap(function(env, snap)
            local m1 = env:add_monitor({
                name = "DP-1", x = 0, y = 0, width = 1920, height = 1080,
                reserved = { 0, 0, 0, 48 },
            })
            local m2 = env:add_monitor({
                name = "DP-2", x = 1920, y = 0, width = 1920, height = 1080,
                transform = 1, reserved = { 0, 0, 0, 48 },
            })

            local zones = {
                "maximize", "left", "right", "top", "bottom",
                "top-left", "top-right", "bottom-left", "bottom-right",
                "left-65", "right-35",
                "third-left", "third-center", "third-right",
                "quarter-25-left", "center-50", "quarter-25-right",
                "top-65", "bottom-35",
                "vthird-top", "vthird-middle", "vthird-bottom",
            }
            for _, mon in ipairs({ m1, m2 }) do
                local area = snap.usable_area(mon, 4, 0)
                for _, z in ipairs(zones) do
                    local r = snap.zone_rect(z, area, 4)
                    assert_inside(t, r, area, mon.name .. ":" .. z)
                end
            end
        end)
    end)

    t.case("snap: adjacent-monitor guard prevents false edge snaps on shared output seams", function()
        with_fresh_snap(function(env, snap)
            local m1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080, reserved = { 0, 0, 0, 48 } })
            local m2 = env:add_monitor({ name = "DP-2", x = 1920, y = 0, width = 1920, height = 1080, reserved = { 0, 0, 0, 48 } })
            local mr1 = snap.monitor_rect(m1)
            local mr2 = snap.monitor_rect(m2)
            local mons = { mr1, mr2 }
            local a1 = snap.usable_area(mr1, 4, 0)
            local a2 = snap.usable_area(mr2, 4, 0)

            -- Shared seam: right edge of DP-1 and left edge of DP-2 must NOT arm edge snap
            t.eq(snap.snap_zone(nil, a1, mr1, { x = 1915, y = 500 }, mons), "")
            t.eq(snap.snap_zone(nil, a2, mr2, { x = 1925, y = 500 }, mons), "")

            -- Outer edges & corners MUST arm properly
            t.eq(snap.snap_zone(nil, a1, mr1, { x = 4, y = 500 }, mons), "left")
            t.eq(snap.snap_zone(nil, a2, mr2, { x = 3835, y = 500 }, mons), "right")
            t.eq(snap.snap_zone(nil, a1, mr1, { x = 960, y = 6 }, mons), "maximize")
            t.eq(snap.snap_zone(nil, a1, mr1, { x = 10, y = 10 }, mons), "top-left")
            t.eq(snap.snap_zone(nil, a2, mr2, { x = 3830, y = 10 }, mons), "top-right")
            t.eq(snap.snap_zone(nil, a1, mr1, { x = 10, y = 1024 }, mons), "bottom-left")

            -- Dragging by center of title bar pushes window body well past screen edge
            -- (raw.x = -295 on left, raw.x = 1620+600=2220 on right): cursor at edge
            -- MUST still arm snap zone (regression for real pointer edge drag).
            local raw_left = { x = -295, y = 300, w = 600, h = 400 }
            t.eq(snap.snap_zone(raw_left, a1, mr1, { x = 5, y = 500 }, mons), "left")
            local raw_right = { x = 3535, y = 300, w = 600, h = 400 }
            t.eq(snap.snap_zone(raw_right, a2, mr2, { x = 3835, y = 500 }, mons), "right")

            -- Top edge snap uses visual screen top (NOT shifted +30px by hyprbars inset)
            local a1_bar = snap.usable_area(mr1, 4, 30)
            t.eq(snap.snap_zone(nil, a1_bar, mr1, { x = 960, y = 40 }, mons), "")
            t.eq(snap.snap_zone(nil, a1_bar, mr1, { x = 960, y = 10 }, mons), "maximize")

            -- Bottom center on landscape does NOT fight the taskbar
            t.eq(snap.snap_zone(nil, a1, mr1, { x = 960, y = 1026 }, mons), "")
        end)
    end)

    t.case("snap: Super+Arrow state machine cycles halves, quarters, maximize, restore, minimize, and cross-monitor hop", function()
        with_fresh_snap(function(env, snap)
            local m1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080, reserved = { 0, 0, 0, 48 } })
            local m2 = env:add_monitor({ name = "DP-2", x = 1920, y = 0, width = 1920, height = 1080, reserved = { 0, 0, 0, 48 } })
            local ws1 = env:add_workspace({ id = 1, monitor = m1 })
            env:add_workspace({ id = 2, monitor = m2 })
            local win = env:add_window({
                address = "0x101", floating = true, workspace = ws1, monitor = m1,
                at = { x = 300, y = 200 }, size = { x = 800, y = 500 },
            })

            snap.enable()

            -- Free -> Left -> Top-Left -> Top-Right -> Right -> Bottom-Right -> Right -> Restore
            t.eq(snap.arrow("left", win), true)
            t.eq(snap.get_entry(win).zone, "left")

            t.eq(snap.arrow("up", win), true)
            t.eq(snap.get_entry(win).zone, "top-left")

            t.eq(snap.arrow("right", win), true)
            t.eq(snap.get_entry(win).zone, "top-right")

            t.eq(snap.arrow("down", win), true)
            t.eq(snap.get_entry(win).zone, "right")

            -- Right on DP-1 + Super+Right hops to DP-2 left half
            t.eq(snap.arrow("right", win), true)
            t.eq(snap.get_entry(win).zone, "left")
            t.eq(snap.get_entry(win).monitor, "DP-2")
            t.eq(win.monitor.name, "DP-2")

            -- Left on DP-2 + Super+Left hops back to DP-1 right half
            t.eq(snap.arrow("left", win), true)
            t.eq(snap.get_entry(win).zone, "right")
            t.eq(win.monitor.name, "DP-1")

            -- Right -> Super+Left restores original pre-snap floating geometry
            t.eq(snap.arrow("left", win), true)
            t.eq(snap.get_entry(win), nil)
            t.eq(win.size.x, 800)
            t.eq(win.size.y, 500)
            t.eq(win.at.x, 300)
            t.eq(win.at.y, 200)

            -- Free -> Up maximizes; Down restores; Down again minimizes
            t.eq(snap.arrow("up", win), true)
            t.eq(snap.is_maximized(win), true)

            t.eq(snap.arrow("down", win), true)
            t.eq(snap.is_maximized(win), false)
            t.eq(win.size.x, 800)

            t.eq(snap.arrow("down", win), true)
            t.eq(win.workspace.name, "special:minimized")
        end)
    end)

    t.case("snap: drag timer runs only while button held (zero idle wakeups), previews, snaps, and restores on pull-away", function()
        with_fresh_snap(function(env, snap)
            local m1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080, reserved = { 0, 0, 0, 48 } })
            local ws1 = env:add_workspace({ id = 1, monitor = m1 })
            local win = env:add_window({
                address = "0x202", floating = true, workspace = ws1, monitor = m1,
                at = { x = 400, y = 200 }, size = { x = 700, y = 450 },
            })

            snap.enable()
            -- Idle: no timer created/enabled yet
            t.eq(#env.timers, 0)

            -- Press mouse on window -> timer starts
            env.cursor_pos = { x = 500, y = 210 }
            snap._on_button_press()
            t.eq(#env.timers, 1)
            t.eq(env.timers[1]:is_enabled(), true)

            -- Simulate Hyprland moving window near left edge while cursor hits left edge
            win.at = { x = 10, y = 200 }
            env.cursor_pos = { x = 5, y = 400 }
            snap._on_drag_tick()
            t.ok(#env.events >= 1, "expected preview event")
            t.ok(env.events[#env.events]:match("^muda%-snap>>preview>>DP%-1,left,") ~= nil, "expected left preview")

            -- Release -> snaps to left, clears preview, stops timer
            snap._on_button_release()
            t.eq(env.timers[1]:is_enabled(), false)
            t.eq(snap.get_entry(win).zone, "left")
            t.eq(env.events[#env.events], "muda-snap>>preview>>clear")

            -- Now drag the snapped window away from the edge -> restores 700x450 under cursor
            env.cursor_pos = { x = 200, y = 20 }
            snap._on_button_press()
            t.eq(env.timers[1]:is_enabled(), true)
            win.at = { x = 350, y = 180 }
            env.cursor_pos = { x = 600, y = 220 }
            snap._on_drag_tick()
            t.eq(snap.get_entry(win), nil)
            t.eq(win.size.x, 700)
            t.eq(win.size.y, 450)

            snap._on_button_release()
            t.eq(env.timers[1]:is_enabled(), false)

            -- Disable turns everything off cleanly
            snap.disable()
            t.eq(snap.is_enabled(), false)
            env.cursor_pos = { x = 500, y = 210 }
            snap._on_button_press()
            t.eq(env.timers[1]:is_enabled(), false)
        end)
    end)

    t.case("snap: double-click uses oneshot timer (slow clicks ignored) and yields to hyprbars.on_double_click", function()
        with_fresh_snap(function(env, snap)
            local m1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080, reserved = { 0, 0, 0, 48 } })
            local ws1 = env:add_workspace({ id = 1, monitor = m1 })
            env.loaded_plugins[#env.loaded_plugins + 1] = { name = "hyprbars" }
            env.hl.config({ plugin = { hyprbars = { bar_height = 30 } } })

            local win = env:add_window({
                address = "0x303", class = "foot", floating = true, workspace = ws1, monitor = m1,
                at = { x = 300, y = 200 }, size = { x = 700, y = 450 },
            })

            snap.enable()

            -- Slow click: oneshot timer fires before second click -> must NOT maximize
            env.cursor_pos = { x = 450, y = 185 }
            snap._on_button_press()
            snap._on_button_release()
            local click_timer = nil
            for i = #env.timers, 1, -1 do
                if env.timers[i].opts and env.timers[i].opts.type == "oneshot" then
                    click_timer = env.timers[i]
                    break
                end
            end
            t.ok(click_timer ~= nil, "expected oneshot double-click timer")
            click_timer.cb() -- simulate 350 ms elapsed
            snap._on_button_press()
            snap._on_button_release()
            t.eq(snap.is_maximized(win), false)

            -- Fast double-click (before oneshot expires) -> maximizes
            snap._on_button_press()
            snap._on_button_release()
            t.eq(snap.is_maximized(win), true)

            -- When plugin.hyprbars.on_double_click is set, snap.lua must NOT double-toggle
            env.hl.config({ plugin = { hyprbars = { on_double_click = "hyprctl dispatch fullscreen 1" } } })
            env.cursor_pos = { x = 450, y = win.at.y - 12 }
            snap._on_button_press()
            snap._on_button_release()
            snap._on_button_press()
            snap._on_button_release()
            t.eq(snap.is_maximized(win), true)

            -- Clicking within 138px caption button strip (3 x 46px) must NOT trigger double-click maximize
            env.hl.config({ plugin = { hyprbars = { on_double_click = "" } } })
            local w_btn = env:add_window({
                address = "0x304", class = "foot", floating = true, workspace = ws1, monitor = m1,
                at = { x = 300, y = 200 }, size = { x = 700, y = 450 },
            })
            env.active_window = w_btn
            -- 120px from right edge (inside Minimize button at 92..138px) -> ignored
            env.cursor_pos = { x = 300 + 700 - 120, y = 185 }
            snap._on_button_press()
            snap._on_button_release()
            snap._on_button_press()
            snap._on_button_release()
            t.eq(snap.is_maximized(w_btn), false)
        end)
    end)

    t.case("snap: hyprbars has_bar, drag hook, visual preview without titlebar gap, and disable cleanup", function()
        with_fresh_snap(function(env, snap)
            local m1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080, reserved = { 0, 0, 0, 48 } })
            local ws1 = env:add_workspace({ id = 1, monitor = m1 })
            env.loaded_plugins[#env.loaded_plugins + 1] = { name = "hyprbars" }
            env.hl.config({ plugin = { hyprbars = { bar_height = 30 } } })

            local drag_hook = nil
            env.hl.plugin.hyprbars.has_bar = function(w)
                return w.class ~= "zenity"
            end
            env.hl.plugin.hyprbars.set_drag_hook = function(fn)
                drag_hook = fn
            end

            local ssd = env:add_window({
                address = "0x321", class = "foot", floating = true, workspace = ws1, monitor = m1,
                at = { x = 400, y = 250 }, size = { x = 600, y = 400 },
            })
            local csd = env:add_window({
                address = "0x322", class = "zenity", floating = true, workspace = ws1, monitor = m1,
                at = { x = 500, y = 250 }, size = { x = 400, y = 300 },
            })

            t.eq(snap.titlebar_inset_for(ssd), 30)
            t.eq(snap.titlebar_inset_for(csd), 0)

            snap.enable()
            t.ok(type(drag_hook) == "function", "expected hyprbars drag hook registered")

            -- Drag ssd via hyprbars drag hook to left edge (with window body extending off-screen)
            env.cursor_pos = { x = 700, y = 235 }
            drag_hook("press", ssd)
            ssd.at = { x = -295, y = 415 }
            env.cursor_pos = { x = 5, y = 400 }
            snap._on_drag_tick()

            -- Visual preview starts at y=4 (full frame including titlebar), not y=34
            local last_ev = env.events[#env.events]
            t.ok(last_ev ~= nil and last_ev:match("^muda%-snap>>preview>>DP%-1,left,4,4,") ~= nil,
                "expected preview y=4 (got " .. tostring(last_ev) .. ")")

            drag_hook("release", ssd)
            t.eq(snap.get_entry(ssd).zone, "left")
            -- Client geometry sits below the 30px titlebar (y = 4 + 30 = 34)
            t.eq(ssd.at.y, 34)

            -- disable() clears drag hook and snap entries cleanly
            snap.disable()
            t.eq(drag_hook, nil)
            t.eq(snap.get_entry(ssd), nil)
        end)
    end)

    t.case("snap: resizing a snapped window drags its adjacent snapped neighbour via follow_edge", function()
        with_fresh_snap(function(env, snap)
            local m1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080, reserved = { 0, 0, 0, 48 } })
            local ws1 = env:add_workspace({ id = 1, monitor = m1 })
            local w1 = env:add_window({
                address = "0x311", class = "foot", floating = true, workspace = ws1, monitor = m1,
                at = { x = 100, y = 100 }, size = { x = 600, y = 400 },
            })
            local w2 = env:add_window({
                address = "0x312", class = "kwrite", floating = true, workspace = ws1, monitor = m1,
                at = { x = 200, y = 100 }, size = { x = 600, y = 400 },
            })

            snap.enable()
            snap.snap_zone_to_window("left", w1)
            snap.snap_zone_to_window("right", w2)
            local w1_before = w1.size.x
            local w2_before = w2.size.x

            -- Simulate border resize widening w1 by +120px
            env.active_window = w1
            env.cursor_pos = { x = w1.at.x + w1.size.x - 1, y = 300 }
            snap._on_button_press()
            w1.size.x = w1_before + 120
            snap._on_drag_tick()
            snap._on_button_release()

            t.eq(w2.size.x, w2_before - 120)
            t.eq(w2.at.x, w1.at.x + w1.size.x + 4)
        end)
    end)
end

return {
    run = run,
}
