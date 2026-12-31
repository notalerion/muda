-- SPDX-License-Identifier: GPL-3.0-or-later
-- Unit tests for hypr/hyprland/floating.lua (M1).

local mock_hl = require("mock_hl")

local function with_fresh_floating(fn)
    local tmp_float   = os.tmpname()
    local tmp_min     = os.tmpname()
    local tmp_desktop = os.tmpname()
    os.remove(tmp_float)
    os.remove(tmp_min)
    os.remove(tmp_desktop)
    _G.MUDA_FLOATING_STATE = tmp_float
    _G.MUDA_MINIMIZE_STATE = tmp_min
    _G.MUDA_DESKTOP_STATE  = tmp_desktop

    local env = mock_hl.new()
    _G.hl = env.hl

    package.loaded["utils.functions"]   = nil
    package.loaded["hyprland.minimize"] = nil
    package.loaded["hyprland.snap"]     = nil
    package.loaded["hyprland.floating"] = nil
    package.loaded["hyprland.zones"]    = nil
    package.loaded["utils.windows"]     = nil

    local snap     = require("hyprland.snap")
    local floating = require("hyprland.floating")

    local ok, err = pcall(fn, env, floating, snap, tmp_float, tmp_desktop)

    snap.disable()
    floating.disable()
    os.remove(tmp_float)
    os.remove(tmp_float .. ".tmp")
    os.remove(tmp_min)
    os.remove(tmp_min .. ".tmp")
    os.remove(tmp_desktop)
    os.remove(tmp_desktop .. ".tmp")
    _G.MUDA_FLOATING_STATE = nil
    _G.MUDA_MINIMIZE_STATE = nil
    _G.MUDA_DESKTOP_STATE  = nil

    if not ok then
        error(err, 0)
    end
end

local function run(t)
    t.case("floating: new windows open floating centred, oversized windows shrink, and never span two screens", function()
        with_fresh_floating(function(env, floating, snap)
            local m1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080, reserved = { 0, 0, 0, 48 } })
            local m2 = env:add_monitor({ name = "HDMI-1", x = 1920, y = 0, width = 1920, height = 1080, transform = 1, reserved = { 0, 0, 0, 48 } })
            local ws1 = env:add_workspace({ id = 1, monitor = m1 })
            local ws2 = env:add_workspace({ id = 2, monitor = m2 })

            floating.enable()
            t.eq(#env.window_rules, 1)
            t.eq(env.window_rules[1]:is_enabled(), true)

            -- 1. Unplaced window (at 0,0) gets centred inside usable area (1920x1032)
            local w1 = env:add_window({
                address = "0x401", class = "kitty", floating = false, workspace = ws1, monitor = m1,
                at = { x = 0, y = 0 }, size = { x = 800, y = 500 },
            })
            floating.place_new_window(w1)
            t.eq(w1.floating, true)
            t.eq(w1.at.x, 560)  -- (1920 - 800) / 2
            t.eq(w1.at.y, 266)  -- (1032 - 500) / 2

            -- 2. Window attempting to span across DP-1 and HDMI-1 is pulled strictly onto DP-1
            local w2 = env:add_window({
                address = "0x402", class = "kwrite", floating = true, workspace = ws1, monitor = m1,
                at = { x = 1600, y = 100 }, size = { x = 800, y = 600 },
            })
            floating.place_new_window(w2)
            local a1 = snap.usable_area(m1, 0, 0)
            t.ok(w2.at.x >= a1.x and w2.at.x + w2.size.x <= a1.x + a1.w, "w2 must not span into HDMI-1")
            t.ok(w2.at.y >= a1.y and w2.at.y + w2.size.y <= a1.y + a1.h, "w2 must stay above taskbar")

            -- 3. Oversized window on rotated portrait screen (1080x1872 usable) is shrunk and centred
            local w3 = env:add_window({
                address = "0x403", class = "gimp", floating = true, workspace = ws2, monitor = m2,
                at = { x = 1920, y = 0 }, size = { x = 1600, y = 900 },
            })
            floating.place_new_window(w3)
            local a2 = snap.usable_area(m2, 0, 0)
            t.ok(w3.size.x <= a2.w and w3.size.y <= a2.h, "oversized window must shrink to fit rotated screen")
            t.ok(w3.at.x >= a2.x and w3.at.x + w3.size.x <= a2.x + a2.w)

            -- 4. App that places itself cleanly inside usable area keeps its requested position
            local w4 = env:add_window({
                address = "0x404", class = "kcalc", floating = true, workspace = ws1, monitor = m1,
                at = { x = 250, y = 180 }, size = { x = 360, y = 420 },
            })
            floating.place_new_window(w4)
            t.eq(w4.at.x, 250)
            t.eq(w4.at.y, 180)

            -- 5. Unsaved siblings centered by Hyprland cascade past each other (1st, 2nd, 3rd)
            local s1 = env:add_window({
                address = "0x405", class = "foot", floating = true, workspace = ws1, monitor = m1,
                at = { x = 640, y = 340 }, size = { x = 640, y = 400 },
            })
            floating.place_new_window(s1)
            t.eq(s1.at.x, 640)
            t.eq(s1.at.y, 340)

            local s2 = env:add_window({
                address = "0x406", class = "foot", floating = true, workspace = ws1, monitor = m1,
                at = { x = 640, y = 340 }, size = { x = 640, y = 400 },
            })
            floating.place_new_window(s2)
            t.eq(s2.at.x, 668)
            t.eq(s2.at.y, 368)

            local s3 = env:add_window({
                address = "0x407", class = "foot", floating = true, workspace = ws1, monitor = m1,
                at = { x = 640, y = 340 }, size = { x = 640, y = 400 },
            })
            floating.place_new_window(s3)
            t.eq(s3.at.x, 696)
            t.eq(s3.at.y, 396)

            -- 6. Sibling on another workspace (e.g. minimized) does NOT trigger false cascade
            local empty = env:add_workspace({ id = 2, monitor = m1 })
            local ws_min = env:add_workspace({ id = -99, name = "special:minimized", special = true })
            local m_win = env:add_window({
                address = "0x408", class = "alacritty", floating = true, workspace = ws_min, monitor = m1,
                at = { x = 640, y = 340 }, size = { x = 640, y = 400 },
            })
            local active_win = env:add_window({
                address = "0x409", class = "alacritty", floating = true, workspace = empty, monitor = m1,
                at = { x = 640, y = 340 }, size = { x = 640, y = 400 },
            })
            floating.place_new_window(active_win)
            t.eq(active_win.at.x, 640)
            t.eq(active_win.at.y, 340)
            t.ok(m_win.workspace.special == true)
        end)
    end)

    t.case("floating: remembers last position per app, cascades siblings, and persists versioned JSON", function()
        with_fresh_floating(function(env, floating, _, tmp_state)
            local m1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080, reserved = { 0, 0, 0, 48 } })
            local ws1 = env:add_workspace({ id = 1, monitor = m1 })

            floating.enable()

            local w1 = env:add_window({
                address = "0x501", class = "org.kde.kcalc", floating = true, workspace = ws1, monitor = m1,
                at = { x = 1100, y = 140 }, size = { x = 420, y = 520 },
            })
            env:close_window(w1)

            env:run_timers()
            local saved = require("utils.files").read(tmp_state).positions["org.kde.kcalc"]
            t.ok(saved ~= nil, "expected saved position")
            t.eq(saved.x_rel, 1100)
            t.eq(saved.y_rel, 140)
            t.eq(saved.w, 420)
            t.eq(saved.h, 520)

            -- Verify stored JSON carries version = 1
            local f = io.open(tmp_state, "r")
            t.ok(f ~= nil, "state file should be written")
            local raw = f:read("*a")
            f:close()
            t.ok(raw:find('"version":1', 1, true) ~= nil, "stored state must be versioned")

            -- Reopen app -> restores saved position
            local w2 = env:add_window({
                address = "0x502", class = "org.kde.kcalc", floating = true, workspace = ws1, monitor = m1,
                at = { x = 0, y = 0 }, size = { x = 300, y = 300 },
            })
            floating.place_new_window(w2)
            t.eq(w2.at.x, 1100)
            t.eq(w2.at.y, 140)
            t.eq(w2.size.x, 420)
            t.eq(w2.size.y, 520)

            -- Opening a second instance while w2 is at (1100, 140) cascades by +28,+28
            local w3 = env:add_window({
                address = "0x503", class = "org.kde.kcalc", floating = true, workspace = ws1, monitor = m1,
                at = { x = 0, y = 0 }, size = { x = 300, y = 300 },
            })
            floating.place_new_window(w3)
            -- Opening a third instance cascades again (never covers the second)
            local w4 = env:add_window({
                address = "0x504", class = "org.kde.kcalc", floating = true, workspace = ws1, monitor = m1,
                at = { x = 0, y = 0 }, size = { x = 300, y = 300 },
            })
            floating.place_new_window(w4)
            t.eq(w4.at.x, 1156)
            t.eq(w4.at.y, 196)

            -- Leaving the profile re-tiles windows floated under it
            floating.disable()
            t.eq(w2.floating, false)
            t.eq(w3.floating, false)
            t.eq(w4.floating, false)
        end)
    end)

    t.case("floating: creates missing parent directory and refuses to overwrite newer schema version", function()
        with_fresh_floating(function(env, floating)
            local m1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080 })
            local ws1 = env:add_workspace({ id = 1, monitor = m1 })

            local nested_dir = "/tmp/muda-test-float-" .. tostring(math.random(100000, 999999))
            local nested_file = nested_dir .. "/sub/positions.json"
            _G.MUDA_FLOATING_STATE = nested_file

            floating.enable()
            local w1 = env:add_window({
                address = "0x511", class = "foot", floating = true, workspace = ws1, monitor = m1,
                at = { x = 200, y = 120 }, size = { x = 700, y = 400 },
            })
            env:close_window(w1)
            env:run_timers()

            local f = io.open(nested_file, "r")
            t.ok(f ~= nil, "should create parent dir and write positions file")
            f:close()

            -- Write a future schema v99 file and reload: must NOT overwrite it on close
            local fw = io.open(nested_file, "w")
            fw:write('{"version":99,"positions":{"future":{"x_rel":1,"y_rel":2,"w":3,"h":4}}}')
            fw:close()

            floating.disable()
            package.loaded["hyprland.floating"] = nil
            floating = require("hyprland.floating")
            floating.enable()
            local w2 = env:add_window({
                address = "0x512", class = "foot", floating = true, workspace = ws1, monitor = m1,
                at = { x = 300, y = 200 }, size = { x = 600, y = 350 },
            })
            env:close_window(w2)
            env:run_timers()

            local fr = io.open(nested_file, "r")
            local kept = fr:read("*a")
            fr:close()
            t.ok(kept:find('"version":99', 1, true) ~= nil, "must preserve newer schema file untouched")
            os.execute("rm -rf '" .. nested_dir .. "'")
        end)
    end)

    t.case("floating: Super+D and profile-floated tracking survive config reload", function()
        with_fresh_floating(function(env, floating)
            local m1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080 })
            local ws1 = env:add_workspace({ id = 1, monitor = m1 })
            local w1 = env:add_window({
                address = "0x611", class = "foot", floating = true, workspace = ws1, monitor = m1,
                at = { x = 640, y = 340 }, size = { x = 640, y = 400 },
            })
            local base_floater = env:add_window({
                address = "0x612", class = "zenity", floating = true, workspace = ws1, monitor = m1,
                at = { x = 200, y = 200 }, size = { x = 300, y = 200 },
            })
            base_floater.tags = { "float" }

            floating.enable()
            floating.place_new_window(w1)
            floating.place_new_window(base_floater)
            t.eq(floating.show_desktop(), true)
            t.eq(w1.workspace.name, "special:muda-desktop")

            -- Simulate Hyprland config reload: fresh Lua module instance
            package.loaded["hyprland.floating"] = nil
            local reloaded = require("hyprland.floating")
            reloaded.enable()
            t.eq(reloaded.is_desktop_shown(), true)
            t.eq(reloaded.show_desktop(), true)
            t.eq(w1.workspace.id, 1)

            -- Leaving profile after reload still re-tiles profile-floated windows,
            -- while preserving inherently-floating base-tagged dialogs
            reloaded.disable()
            t.eq(w1.floating, false)
            t.eq(base_floater.floating, true)
        end)
    end)

    t.case("floating: Super+D show_desktop parks visible windows, keeps pinned/inactive untouched, restores on toggle or disable", function()
        with_fresh_floating(function(env, floating)
            local m1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080 })
            local m2 = env:add_monitor({ name = "DP-2", x = 1920, y = 0, width = 1920, height = 1080 })
            local ws1 = env:add_workspace({ id = 1, monitor = m1 })
            local ws2 = env:add_workspace({ id = 2, monitor = m2 })
            local ws3 = env:add_workspace({ id = 3, monitor = m1 }) -- inactive on m1

            local w1 = env:add_window({ address = "0x601", workspace = ws1, monitor = m1 })
            local w2 = env:add_window({ address = "0x602", workspace = ws2, monitor = m2 })
            local pinned = env:add_window({ address = "0x603", workspace = ws1, monitor = m1, pinned = true })
            local hidden_ws = env:add_window({ address = "0x604", workspace = ws3, monitor = m1 })
            env.active_window = w2

            floating.enable()

            -- First Super+D parks w1 and w2, leaves pinned and inactive-ws untouched
            t.eq(floating.show_desktop(), true)
            t.eq(floating.is_desktop_shown(), true)
            t.eq(w1.workspace.name, "special:muda-desktop")
            t.eq(w2.workspace.name, "special:muda-desktop")
            t.eq(pinned.workspace.id, 1)
            t.eq(hidden_ws.workspace.id, 3)

            -- Second Super+D restores both to original workspaces and refocuses w2
            t.eq(floating.show_desktop(), true)
            t.eq(floating.is_desktop_shown(), false)
            t.eq(w1.workspace.id, 1)
            t.eq(w2.workspace.id, 2)
            t.eq(env.active_window, w2)

            -- Park again, then disable() (profile switch) must restore parked windows and disable float rule
            t.eq(floating.show_desktop(), true)
            t.eq(w1.workspace.name, "special:muda-desktop")
            floating.disable()
            t.eq(floating.is_desktop_shown(), false)
            t.eq(w1.workspace.id, 1)
            t.eq(w2.workspace.id, 2)
            t.eq(env.window_rules[1]:is_enabled(), false)
        end)
    end)
end

return {
    run = run,
}
