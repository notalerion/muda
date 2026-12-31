-- Tests for hypr/hyprland/minimize.lua.

local mock_hl = require("mock_hl")

local function with_fresh_minimize(fn)
    local tmp = os.tmpname()
    os.remove(tmp)
    _G.MUDA_MINIMIZE_STATE = tmp

    local env = mock_hl.new()
    _G.hl = env.hl

    package.loaded["utils.functions"] = nil
    package.loaded["hyprland.minimize"] = nil

    local ok, err = pcall(fn, env, tmp)

    os.remove(tmp)
    os.remove(tmp .. ".tmp")
    _G.MUDA_MINIMIZE_STATE = nil

    if not ok then
        error(err, 0)
    end
end

local function load_minimize()
    package.loaded["hyprland.minimize"] = nil
    return require("hyprland.minimize")
end

local function run(t)
    t.case("minimize: window.minimize(win, true) moves silently to special:minimized and restores with focus", function()
        with_fresh_minimize(function(env)
            local dp1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 2560, height = 1440 })
            local ws2 = env:add_workspace({ id = 2, name = "2", monitor = dp1 })
            dp1.active_workspace = ws2

            local win = env:add_window({
                address = "0x1111",
                workspace = ws2,
                monitor = dp1,
                floating = false,
            })

            local mod = load_minimize()
            env:emit("window.minimize", win, true)

            t.eq(win.workspace.name, "special:minimized")
            t.eq(mod.is_minimized(win), true)
            t.eq(env.dispatches[1].op, "window.move")
            t.eq(env.dispatches[1].args.workspace, "special:minimized")
            t.eq(env.dispatches[1].args.follow, false)

            env:clear_dispatches()
            local ok = mod.restore(win)
            t.eq(ok, true)
            t.eq(win.workspace.id, 2)
            t.eq(win.monitor.name, "DP-1")
            t.eq(env.active_window, win)
            t.eq(mod.is_minimized(win), false)

            local last = env.dispatches[#env.dispatches]
            t.eq(last.op, "focus")
            t.eq(last.args.window, win)
        end)
    end)

    t.case("minimize: floating window restores exact workspace, monitor, position and size", function()
        with_fresh_minimize(function(env)
            local dp1  = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 2560, height = 1440 })
            local hdmi = env:add_monitor({ name = "HDMI-A-1", x = 2560, y = 0, width = 1920, height = 1080 })
            local ws1  = env:add_workspace({ id = 1, name = "1", monitor = dp1 })
            local ws4  = env:add_workspace({ id = 4, name = "4", monitor = hdmi })
            dp1.active_workspace  = ws1
            hdmi.active_workspace = ws4

            local win = env:add_window({
                address = "0x2222",
                workspace = ws4,
                monitor = hdmi,
                floating = true,
                at = { x = 2700, y = 180 },
                size = { x = 900, y = 620 },
            })
            env.active_window  = win
            env.active_monitor = hdmi

            local mod = load_minimize()
            -- Keybind path: minimize() with no args targets active window
            t.eq(mod.minimize(), true)
            t.eq(win.workspace.name, "special:minimized")

            -- Mutate geometry while minimized to verify restore sets exact saved geometry
            win.at   = { x = 10, y = 10 }
            win.size = { x = 100, y = 100 }
            env.active_monitor = dp1

            t.eq(mod.restore("address:0x2222"), true)
            t.eq(win.workspace.id, 4)
            t.eq(win.monitor.name, "HDMI-A-1")
            t.eq(win.at.x, 2700)
            t.eq(win.at.y, 180)
            t.eq(win.size.x, 900)
            t.eq(win.size.y, 620)
            t.eq(env.active_window, win)
        end)
    end)

    t.case("minimize: never minimize twice", function()
        with_fresh_minimize(function(env)
            local dp1 = env:add_monitor({ name = "DP-1", width = 1920, height = 1080 })
            local ws1 = env:add_workspace({ id = 1, name = "1", monitor = dp1 })
            local win = env:add_window({
                address = "0x3333",
                workspace = ws1,
                monitor = dp1,
                floating = true,
                at = { x = 200, y = 150 },
                size = { x = 500, y = 400 },
            })

            local mod = load_minimize()
            t.eq(mod.minimize(win), true)
            t.eq(#mod.get_state().order, 1)

            env:clear_dispatches()
            t.eq(mod.minimize(win), false)
            env:emit("window.minimize", win, true)
            t.eq(#env.dispatches, 0)
            t.eq(#mod.get_state().order, 1)

            -- Origin workspace must remain 1, not special:minimized
            t.eq(mod.get_state().entries["0x3333"].workspace_addressable, "1")
        end)
    end)

    t.case("minimize: destroyed origin workspace is moved back to original monitor", function()
        with_fresh_minimize(function(env)
            local dp1  = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 2560, height = 1440 })
            local hdmi = env:add_monitor({ name = "HDMI-A-1", x = 2560, y = 0, width = 1920, height = 1080 })
            local ws1  = env:add_workspace({ id = 1, name = "1", monitor = dp1 })
            local ws5  = env:add_workspace({ id = 5, name = "5", monitor = hdmi })
            local ws6  = env:add_workspace({ id = 6, name = "6", monitor = hdmi })
            dp1.active_workspace  = ws1
            hdmi.active_workspace = ws5

            local win = env:add_window({
                address = "0x4444",
                workspace = ws5,
                monitor = hdmi,
            })

            local mod = load_minimize()
            t.eq(mod.minimize(win), true)

            -- Simulate Hyprland destroying empty ws5 while user switched hdmi to ws6 and focused dp1
            hdmi.active_workspace = ws6
            env:remove_workspace(ws5)
            env.active_monitor = dp1

            t.eq(mod.restore(win), true)
            t.eq(win.workspace.id, 5)
            t.eq(win.monitor.name, "HDMI-A-1")
            t.eq(env.active_window, win)
        end)
    end)

    t.case("minimize: gone monitor falls back to active monitor and clamps floating window to visible area", function()
        with_fresh_minimize(function(env)
            -- Active monitor is rotated portrait (1200x1920 logical) with left bar 48px and top bar 32px
            local portrait = env:add_monitor({
                name = "DP-1",
                x = 0,
                y = 0,
                mode = { width = 1920, height = 1200 },
                scale = 1,
                transform = 1,
                reserved = { 48, 32, 0, 0 },
            })
            local gone = env:add_monitor({
                name = "HDMI-A-1",
                x = 1200,
                y = 0,
                mode = { width = 2560, height = 1440 },
                scale = 1,
                transform = 0,
            })
            local ws1 = env:add_workspace({ id = 1, name = "1", monitor = portrait })
            local ws3 = env:add_workspace({ id = 3, name = "3", monitor = gone })
            portrait.active_workspace = ws1
            gone.active_workspace     = ws3

            -- Oversized window placed far right on the wide gone monitor
            local big = env:add_window({
                address = "0x5551",
                workspace = ws3,
                monitor = gone,
                floating = true,
                at = { x = 1200 + 1800, y = 100 },
                size = { x = 1400, y = 900 },
            })
            -- Small window hugging top-left of gone monitor (would overlap reserved bars if unclamped)
            local edge = env:add_window({
                address = "0x5552",
                workspace = ws3,
                monitor = gone,
                floating = true,
                at = { x = 1200 + 10, y = 5 },
                size = { x = 400, y = 300 },
            })

            local mod = load_minimize()
            t.eq(mod.minimize(big), true)
            t.eq(mod.minimize(edge), true)

            -- Unplug HDMI-A-1; portrait DP-1 is active
            env:remove_monitor("HDMI-A-1")
            env.active_monitor = portrait

            -- Restore oversized window: visible area is x=48, y=32, w=1152, h=1888
            t.eq(mod.restore(big), true)
            t.eq(big.monitor.name, "DP-1")
            t.eq(big.workspace.id, 1)
            t.eq(big.size.x, 1152)
            t.eq(big.size.y, 900)
            t.eq(big.at.x, 48)
            t.eq(big.at.y, 100)
            t.eq(env.active_window, big)

            -- Restore edge window: clamped to x >= 48, y >= 32
            t.eq(mod.restore(edge), true)
            t.eq(edge.monitor.name, "DP-1")
            t.eq(edge.workspace.id, 1)
            t.eq(edge.size.x, 400)
            t.eq(edge.size.y, 300)
            t.eq(edge.at.x, 48)
            t.eq(edge.at.y, 32)
            t.eq(env.active_window, edge)
        end)
    end)

    t.case("minimize: gone monitor clamping respects fractional scale and named reserved table", function()
        with_fresh_minimize(function(env)
            local scaled = env:add_monitor({
                name = "eDP-1",
                x = 0,
                y = 0,
                mode = { width = 1920, height = 1080 },
                scale = 1.5, -- logical 1280x720
                transform = 0,
                reserved = { left = 40, top = 20, right = 0, bottom = 0 }, -- visible 1240x700
            })
            local ext = env:add_monitor({
                name = "DP-2",
                x = 1280,
                y = 0,
                mode = { width = 2560, height = 1440 },
                scale = 1,
                transform = 0,
            })
            local ws1 = env:add_workspace({ id = 1, name = "1", monitor = scaled })
            local ws2 = env:add_workspace({ id = 2, name = "2", monitor = ext })
            scaled.active_workspace = ws1
            ext.active_workspace    = ws2

            local win = env:add_window({
                address = "0x5559",
                workspace = ws2,
                monitor = ext,
                floating = true,
                at = { x = 1280 + 1600, y = 800 },
                size = { x = 600, y = 500 },
            })

            local mod = load_minimize()
            t.eq(mod.minimize(win), true)

            env:remove_monitor("DP-2")
            env.active_monitor = scaled

            t.eq(mod.restore(win), true)
            t.eq(win.monitor.name, "eDP-1")
            t.eq(win.size.x, 600)
            t.eq(win.size.y, 500)
            -- Max x = 40 + 1240 - 600 = 680; max y = 20 + 700 - 500 = 220
            t.eq(win.at.x, 680)
            t.eq(win.at.y, 220)
        end)
    end)

    t.case("minimize: prune on close and LIFO restore_last", function()
        with_fresh_minimize(function(env)
            local dp1 = env:add_monitor({ name = "DP-1", width = 1920, height = 1080 })
            local ws1 = env:add_workspace({ id = 1, name = "1", monitor = dp1 })
            local w1  = env:add_window({ address = "0x6661", workspace = ws1, monitor = dp1 })
            local w2  = env:add_window({ address = "0x6662", workspace = ws1, monitor = dp1 })
            local w3  = env:add_window({ address = "0x6663", workspace = ws1, monitor = dp1 })

            local mod = load_minimize()
            t.eq(mod.minimize(w1), true)
            t.eq(mod.minimize(w2), true)
            t.eq(mod.minimize(w3), true)
            t.eq(#mod.get_state().order, 3)

            -- Close most recent minimized window (w3); state must prune it
            env:close_window(w3)
            t.eq(mod.is_minimized("0x6663"), false)
            t.eq(#mod.get_state().order, 2)

            -- LIFO: restore_last restores w2, then w1, then returns false
            t.eq(mod.restore_last(), true)
            t.eq(env.active_window, w2)
            t.eq(w2.workspace.id, 1)

            t.eq(mod.restore_last(), true)
            t.eq(env.active_window, w1)
            t.eq(w1.workspace.id, 1)

            t.eq(mod.restore_last(), false)
        end)
    end)

    t.case("minimize: state survives config reload and prunes closed windows on recovery", function()
        with_fresh_minimize(function(env)
            local dp1  = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 2560, height = 1440 })
            local hdmi = env:add_monitor({ name = "HDMI-A-1", x = 2560, y = 0, width = 1920, height = 1080 })
            local ws1  = env:add_workspace({ id = 1, name = "1", monitor = dp1 })
            local ws3  = env:add_workspace({ id = 3, name = "3", monitor = hdmi })
            dp1.active_workspace  = ws1
            hdmi.active_workspace = ws3

            local kept = env:add_window({
                address = "0x7771",
                workspace = ws3,
                monitor = hdmi,
                floating = true,
                at = { x = 2800, y = 240 },
                size = { x = 750, y = 520 },
            })
            local dead = env:add_window({
                address = "0x7772",
                workspace = ws1,
                monitor = dp1,
            })

            local mod1 = load_minimize()
            t.eq(mod1.minimize(kept), true)
            t.eq(mod1.minimize(dead), true)

            -- Simulate Hyprland config reload: drop Lua listeners and reload module fresh,
            -- and simulate `dead` having vanished before reload.
            env:clear_listeners()
            for i, w in ipairs(env.windows) do
                if w == dead then
                    table.remove(env.windows, i)
                    break
                end
            end

            local mod2 = load_minimize()
            t.eq(mod2.is_minimized(kept), true)
            t.eq(mod2.is_minimized("0x7772"), false)
            t.eq(#mod2.get_state().order, 1)

            -- Restore after reload must still remember exact workspace, monitor and floating geometry
            t.eq(mod2.restore_last(), true)
            t.eq(kept.workspace.id, 3)
            t.eq(kept.monitor.name, "HDMI-A-1")
            t.eq(kept.at.x, 2800)
            t.eq(kept.at.y, 240)
            t.eq(kept.size.x, 750)
            t.eq(kept.size.y, 520)
            t.eq(env.active_window, kept)
        end)
    end)

    t.case("minimize: window.minimize(win, false) restores and nil event is ignored", function()
        with_fresh_minimize(function(env)
            local dp1 = env:add_monitor({ name = "DP-1", width = 1920, height = 1080 })
            local ws1 = env:add_workspace({ id = 1, name = "1", monitor = dp1 })
            local win = env:add_window({ address = "0x8881", workspace = ws1, monitor = dp1 })
            env.active_window = win

            local mod = load_minimize()
            env:emit("window.minimize", nil, true)
            t.eq(mod.is_minimized(win), false)

            env:emit("window.minimize", win, true)
            t.eq(mod.is_minimized(win), true)

            env:emit("window.minimize", win, false)
            t.eq(mod.is_minimized(win), false)
            t.eq(win.workspace.id, 1)
            t.eq(env.active_window, win)
        end)
    end)

    t.case("minimize: address selector formats and external workspace move pruning", function()
        with_fresh_minimize(function(env)
            local dp1 = env:add_monitor({ name = "DP-1", width = 1920, height = 1080 })
            local ws1 = env:add_workspace({ id = 1, name = "1", monitor = dp1 })
            local ws2 = env:add_workspace({ id = 2, name = "2", monitor = dp1 })
            local win = env:add_window({ address = "0xAbCd", workspace = ws1, monitor = dp1 })

            local mod = load_minimize()
            t.eq(mod.minimize("abcd"), true)
            t.eq(mod.is_minimized("address:0xABCD"), true)
            t.eq(mod.restore("0xabcd"), true)
            t.eq(mod.is_minimized(win), false)

            -- Re-minimize, then externally move window out of special:minimized
            t.eq(mod.minimize("address:0xabcd"), true)
            t.eq(mod.is_minimized(win), true)
            env.hl.dispatch(env.hl.dsp.window.move({ window = win, workspace = 2, follow = false }))
            t.eq(win.workspace, ws2)
            t.eq(mod.is_minimized(win), false)
            -- Can be minimized again cleanly
            t.eq(mod.minimize(win), true)
            t.eq(mod.get_state().entries["0xabcd"].workspace_addressable, "2")
        end)
    end)

    t.case("minimize: still-present monitor rotated, moved, or rescaled clamps floating window", function()
        with_fresh_minimize(function(env)
            local dp1 = env:add_monitor({
                name = "DP-1",
                x = 0,
                y = 0,
                mode = { width = 1920, height = 1200 },
                scale = 1,
                transform = 0,
            })
            local dp2 = env:add_monitor({
                name = "DP-2",
                x = 1920,
                y = 0,
                mode = { width = 1920, height = 1080 },
                scale = 1,
                transform = 0,
            })
            local ws1 = env:add_workspace({ id = 1, name = "1", monitor = dp1 })
            local ws2 = env:add_workspace({ id = 2, name = "2", monitor = dp2 })
            dp1.active_workspace = ws1
            dp2.active_workspace = ws2

            local w_rot = env:add_window({
                address = "0x9001",
                workspace = ws1,
                monitor = dp1,
                floating = true,
                at = { x = 1400, y = 100 },
                size = { x = 500, y = 400 },
            })
            local w_mov = env:add_window({
                address = "0x9002",
                workspace = ws2,
                monitor = dp2,
                floating = true,
                at = { x = 2500, y = 120 }, -- offset +580 from DP-2 origin 1920
                size = { x = 500, y = 400 },
            })

            local mod = load_minimize()
            t.eq(mod.minimize(w_rot), true)
            t.eq(mod.minimize(w_mov), true)

            -- Rotate DP-1 to portrait (1200x1920) and move DP-2 to x=0
            dp1.transform = 1
            dp2.x = 0

            t.eq(mod.restore(w_rot), true)
            t.eq(w_rot.at.x, 700)
            t.eq(w_rot.at.y, 100)
            t.eq(w_rot.size.x, 500)
            t.eq(w_rot.size.y, 400)

            t.eq(mod.restore(w_mov), true)
            t.eq(w_mov.at.x, 580)
            t.eq(w_mov.at.y, 120)
            t.eq(w_mov.size.x, 500)
            t.eq(w_mov.size.y, 400)
        end)
    end)

    t.case("minimize: failed compositor move does not corrupt state on minimize or restore", function()
        with_fresh_minimize(function(env)
            local dp1 = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080 })
            local ws1 = env:add_workspace({ id = 1, name = "1", monitor = dp1 })
            local win = env:add_window({
                address = "0x9101",
                workspace = ws1,
                monitor = dp1,
                floating = true,
                at = { x = 120, y = 80 },
                size = { x = 640, y = 480 },
            })

            local mod = load_minimize()

            -- Failed minimize must return false and allow minimizing later
            env.reject_window_move = true
            t.eq(mod.minimize(win), false)
            t.eq(mod.is_minimized(win), false)
            t.eq(#mod.get_state().order, 0)

            env.reject_window_move = false
            t.eq(mod.minimize(win), true)
            t.eq(mod.is_minimized(win), true)
            t.eq(#mod.get_state().order, 1)

            -- Failed restore must preserve the saved origin entry
            env.reject_window_move = true
            t.eq(mod.restore(win), false)
            t.eq(mod.is_minimized(win), true)
            t.eq(#mod.get_state().order, 1)
            t.eq(mod.get_state().entries["0x9101"].workspace_addressable, "1")

            -- Once compositor accepts, restore recovers exact saved origin
            env.reject_window_move = false
            t.eq(mod.restore(win), true)
            t.eq(mod.is_minimized(win), false)
            t.eq(win.workspace.id, 1)
            t.eq(win.at.x, 120)
            t.eq(win.at.y, 80)
            t.eq(win.size.x, 640)
            t.eq(win.size.y, 480)
        end)
    end)

    t.case("minimize: named workspace uses addressable_name selector", function()
        with_fresh_minimize(function(env)
            local dp1  = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080 })
            local mail = env:add_workspace({
                id = -1337,
                name = "mail",
                addressable_name = "name:mail",
                monitor = dp1,
            })
            dp1.active_workspace = mail

            local win = env:add_window({
                address = "0x9201",
                workspace = mail,
                monitor = dp1,
            })

            local mod = load_minimize()
            t.eq(mod.minimize(win), true)

            env:clear_dispatches()
            t.eq(mod.restore(win), true)
            t.eq(env.dispatches[1].op, "window.move")
            t.eq(env.dispatches[1].args.workspace, "name:mail")
            t.eq(win.workspace, mail)
        end)
    end)

    t.case("minimize: existing workspace moved to another monitor is not dragged back", function()
        with_fresh_minimize(function(env)
            local monA = env:add_monitor({ name = "DP-1", x = 0, y = 0, width = 1920, height = 1080 })
            local monB = env:add_monitor({ name = "HDMI-A-1", x = 1920, y = 0, width = 1200, height = 1920 })
            local ws1  = env:add_workspace({ id = 1, name = "1", monitor = monA })
            monA.active_workspace = ws1

            local w = env:add_window({
                address = "0x9301",
                workspace = ws1,
                monitor = monA,
                floating = true,
                at = { x = 1400, y = 100 },
                size = { x = 500, y = 400 },
            })
            local other = env:add_window({
                address = "0x9302",
                workspace = ws1,
                monitor = monA,
            })

            local mod = load_minimize()
            t.eq(mod.minimize(w), true)

            -- User moves ws1 (with `other`) from monA to monB
            ws1.monitor = monB
            other.monitor = monB
            monB.active_workspace = ws1

            env:clear_dispatches()
            t.eq(mod.restore(w), true)

            -- ws1 and `other` must stay on monB (no workspace.move dispatched)
            for _, d in ipairs(env.dispatches) do
                t.ok(d.op ~= "workspace.move", "must not move existing workspace back to original monitor")
            end
            t.eq(ws1.monitor, monB)
            t.eq(other.monitor, monB)
            t.eq(w.monitor, monB)
            -- Floating position mapped to monB (x=1920, w=1200): 1920 + 1400 clamped to [1920, 1920+1200-500=2620]
            t.eq(w.at.x, 2620)
            t.eq(w.at.y, 100)
        end)
    end)

    t.case("minimize: unchanged monitor restores partly off-screen or under-bar floating geometry untouched", function()
        with_fresh_minimize(function(env)
            local dp1 = env:add_monitor({
                name = "DP-1",
                x = 0,
                y = 0,
                mode = { width = 1920, height = 1080 },
                scale = 1,
                transform = 0,
                reserved = { 48, 0, 0, 0 },
            })
            local ws1 = env:add_workspace({ id = 1, name = "1", monitor = dp1 })
            dp1.active_workspace = ws1

            local cases = {
                { addr = "0x9401", x = -60,  y = 200, w = 500,  h = 400  },
                { addr = "0x9402", x = 1700, y = 300, w = 500,  h = 400  },
                { addr = "0x9403", x = 0,    y = 0,   w = 1920, h = 1080 },
            }

            local mod = load_minimize()
            for _, c in ipairs(cases) do
                local win = env:add_window({
                    address = c.addr,
                    workspace = ws1,
                    monitor = dp1,
                    floating = true,
                    at = { x = c.x, y = c.y },
                    size = { x = c.w, y = c.h },
                })
                t.eq(mod.minimize(win), true)
                win.at   = { x = 100, y = 100 }
                win.size = { x = 300, y = 300 }

                t.eq(mod.restore(win), true)
                t.eq(win.at.x, c.x, c.addr .. " at.x")
                t.eq(win.at.y, c.y, c.addr .. " at.y")
                t.eq(win.size.x, c.w, c.addr .. " size.x")
                t.eq(win.size.y, c.h, c.addr .. " size.y")
            end
        end)
    end)
end

return { run = run }
