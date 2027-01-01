-- SPDX-License-Identifier: GPL-3.0-or-later
-- Windows and screens as plain rectangles { x, y, w, h }, and what one does to a window again and again.
-- New: snap.lua and floating.lua had each of these for itself.

local GIVEN_BY_A_RULE = "*"

local M = {
    MAXIMIZED         = 1,
    POINTER_PASSED_BY = 1, -- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/desktop/state/FocusState.hpp
}

function M.round(n)
    return math.floor(n + 0.5)
end

function M.clamp(value, low, high)
    return math.max(low, math.min(value, math.max(low, high)))
end

function M.rect(x, y, w, h)
    return { x = M.round(x), y = M.round(y), w = math.max(1, M.round(w)), h = math.max(1, M.round(h)) }
end

function M.contains(r, x, y)
    return x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h
end

function M.near(a, b, tolerance)
    return math.abs(a.x - b.x) <= tolerance and math.abs(a.y - b.y) <= tolerance
        and math.abs(a.w - b.w) <= tolerance and math.abs(a.h - b.h) <= tolerance
end

function M.into(r, area)
    return M.rect(M.clamp(r.x, area.x, area.x + area.w - r.w), M.clamp(r.y, area.y, area.y + area.h - r.h), r.w, r.h)
end

function M.centred(w, h, area)
    return M.rect(area.x + (area.w - w) / 2, area.y + (area.h - h) / 2, w, h)
end

function M.address(text)
    local digits = text:lower():gsub("^address:", ""):gsub("^0x", "")
    return digits:match("^%x+$") and "0x" .. digits or nil
end

function M.key(win)
    return win and win.address and M.address(win.address)
end

function M.find(target)
    if target == nil or target == "" then
        return hl.get_active_window()
    elseif type(target) ~= "string" then
        return target
    end
    local address = M.address(target)
    return hl.get_window(address and "address:" .. address or target)
end

function M.rect_of(win)
    return M.rect(win.at.x, win.at.y, win.size.x, win.size.y)
end

function M.fullscreen(win)
    return tonumber(win.fullscreen) or 0
end

function M.fills_the_screen(win)
    return win ~= nil and M.fullscreen(win) > M.MAXIMIZED
end

function M.has_tag(win, name)
    for _, tag in ipairs(type(win.tags) == "table" and win.tags or {}) do
        if tag == name or tag == name .. GIVEN_BY_A_RULE then
            return true
        end
    end
    return false
end

function M.tag(win, name, on)
    hl.dispatch(hl.dsp.window.tag({ tag = (on and "+" or "-") .. name, window = win }))
end

function M.tag_only(name, target)
    local chosen = M.address(target)
    for _, win in ipairs(hl.get_windows() or {}) do
        local wanted = chosen ~= nil and M.key(win) == chosen
        if wanted ~= M.has_tag(win, name) then
            M.tag(win, name, wanted)
        end
    end
end

function M.float(win, on)
    hl.dispatch(hl.dsp.window.float({ action = on and "on" or "off", window = win }))
end

function M.pin(win, on)
    hl.dispatch(hl.dsp.window.pin({ action = on and "on" or "off", window = win }))
end

function M.is_in_sight(win)
    local desktop = win.monitor and win.monitor.active_workspace
    return desktop ~= nil and win.workspace ~= nil and win.workspace.id == desktop.id
end

function M.is_special(win)
    return win.workspace ~= nil and win.workspace.special == true
end

--- Stands free on a desktop: not tiled, not filling the screen, not put away
function M.is_loose(win)
    return win.floating and win.mapped ~= false and win.monitor ~= nil and M.fullscreen(win) == 0 and not M.is_special(win)
end

function M.mapped(wanted)
    local out = {}
    for _, win in ipairs(hl.get_windows() or {}) do
        if win.mapped ~= false and wanted(win) then out[#out + 1] = win end
    end
    return out
end

function M.in_sight()
    return M.mapped(function(win) return not win.pinned and M.is_in_sight(win) end)
end

function M.last_used_first(wanted)
    local out = M.mapped(wanted)
    table.sort(out, function(a, b) return (a.focus_history_id or 0) < (b.focus_history_id or 0) end)
    return out
end

function M.focus(win)
    hl.dispatch(hl.dsp.focus({ window = win }))
end

function M.maximize(win)
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = win }))
end

function M.move(win, x, y)
    hl.dispatch(hl.dsp.window.move({ x = x, y = y, relative = false, window = win }))
end

function M.put(win, r)
    hl.dispatch(hl.dsp.window.resize({ x = r.w, y = r.h, relative = false, window = win }))
    M.move(win, r.x, r.y)
end

function M.lay(win, mode)
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = mode, window = win }))
end

function M.to_workspace(win, workspace, follow)
    hl.dispatch(hl.dsp.window.move({ window = win, workspace = workspace, follow = follow }))
end

function M.usable(mon)
    return mon and mon.name and mon.name ~= "FALLBACK" and mon.enabled ~= false and not mon.is_mirror
end

function M.monitors()
    local out = {}
    for _, mon in ipairs(hl.get_monitors()) do
        if M.usable(mon) then
            out[#out + 1] = mon
        end
    end
    return out
end

function M.monitor(name)
    for _, mon in ipairs(M.monitors()) do
        if mon.name == name then return mon end
    end
end

function M.monitor_after(name, by)
    local all = M.monitors()
    table.sort(all, function(a, b) return a.x < b.x or a.x == b.x and a.y < b.y end)
    for i, mon in ipairs(all) do
        if mon.name == name then return all[(i - 1 + by) % #all + 1] end
    end
end

--- As it is seen: Hyprland gives width and height neither turned nor scaled
function M.screen(mon)
    if not mon or mon.width <= 0 or mon.height <= 0 then
        return nil
    end
    local scale = mon.scale > 0 and mon.scale or 1
    local w, h = math.floor(mon.width / scale), math.floor(mon.height / scale)
    if mon.transform % 2 == 1 then
        w, h = h, w
    end
    local r, reserved = M.rect(mon.x, mon.y, w, h), mon.reserved
    r.name, r.monitor = mon.name, mon
    r.reserved = {
        left   = M.round(reserved.left or reserved[1] or 0),
        top    = M.round(reserved.top or reserved[2] or 0),
        right  = M.round(reserved.right or reserved[3] or 0),
        bottom = M.round(reserved.bottom or reserved[4] or 0),
    }
    return r
end

function M.pointer_place()
    local at, mon = M.pointer(), hl.get_monitor_at_cursor()
    local screen = at and mon and M.screen(mon)
    return screen and string.format("%s,%d,%d", screen.name, at.x - screen.x, at.y - screen.y) or nil
end

function M.screens()
    local out = {}
    for _, mon in ipairs(hl.get_monitors()) do
        if mon.enabled ~= false then
            out[#out + 1] = M.screen(mon)
        end
    end
    return out
end

function M.leave_fullscreen(win)
    if M.fullscreen(win) ~= 0 then
        hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = win }))
    end
end

function M.ensure_floating(win)
    if not win.floating then
        M.float(win, true)
    end
end

function M.bring_to(win, screen)
    local desktop = screen.monitor.active_workspace
    if desktop and not (win.monitor and win.monitor.name == screen.name) then
        M.to_workspace(win, desktop.addressable_name, true)
    end
end

function M.any_layer(wanted)
    for _, layer in ipairs(hl.get_layers()) do
        if layer.mapped and wanted(layer) then return true end
    end
    return false
end

function M.pointer()
    local at = hl.get_cursor_pos()
    return at and { x = M.round(at.x), y = M.round(at.y) }
end

return M
