-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Puts a style on Hyprland and takes it off again: hypr/profiles/<name>.lua says what it changes.
-- Whatever is changed says at once how it is taken back; taking off does that from the last to the first.

local files       = require("utils.files")
local kept_config = require("utils.kept_config")
local animations  = require("hyprland.animations")
local decoration  = require("hyprland.decoration")
local keymap      = require("hyprland.keymap")
local frame       = require("hyprland.frame")

local DEFAULT_PROFILE = "default"

local function as_given(value)
    return value
end

local LOOK = {
    mode         = function(value) return value == "light" and "light" or "dark" end,
    accent       = function(value) return type(value) == "string" and value:match("^#%x%x%x%x%x%x$") or "#4CC2FF" end,
    accent_frame = function(value) return value == true end,
    tint         = function(value) return type(value) == "number" and math.max(0, math.min(100, math.floor(value))) or 0 end,
    blur         = as_given,
    clear        = as_given,
    softness     = as_given,
    fade         = as_given,
    corners      = as_given,
    border       = as_given,
    shadow       = as_given,
    ramp         = as_given,
}

local function clean_look(look)
    local given, out = type(look) == "table" and look or {}, {}
    for name, clean in pairs(LOOK) do
        out[name] = clean(given[name])
    end
    return out
end

local function same_look(a, b)
    for name in pairs(LOOK) do
        if a[name] ~= b[name] then
            return false
        end
    end
    return true
end

local worn       = { name = DEFAULT_PROFILE, look = clean_look() }
local undo       = {}
local made_rules = {}

local function same_style(a, b)
    return a.name == b.name and a.fallback == b.fallback and a.file == b.file
end

local function warn(text)
    hl.notification.create({ text = text, timeout = 5000, icon = "warning" })
end

local function is_safe_name(name)
    return type(name) == "string" and name:match("^[a-zA-Z0-9_%-]+$") ~= nil
end

local function profiles_dir()
    local hypr = debug.getinfo(1, "S").source:match("^@(.+)/hyprland/[^/]+$")
    return MUDA_HYPR_PROFILES_DIR or hypr and hypr .. "/profiles" or files.config("hypr/profiles")
end

local function state_path()
    return os.getenv("MUDA_HYPR_PROFILE_STATE") or MUDA_HYPR_PROFILE_STATE or files.session("muda-profile.json")
end

local function save(style)
    files.write(state_path(), { name = style.name, fallback = style.fallback, look = style.look })
end

local function file_of(name, fallback)
    for _, each in ipairs({ name, fallback }) do
        local path = profiles_dir() .. "/" .. each .. ".lua"
        if files.exists(path) then
            return path
        end
    end
end

local function read_spec(path)
    local ok, spec = pcall(dofile, path)
    if not ok then
        return nil, "failed to load profile " .. path .. ": " .. tostring(spec)
    elseif type(spec) ~= "table" then
        return nil, "profile " .. path .. " must return a table"
    end
    return spec
end

local function later(way_back)
    undo[#undo + 1] = way_back
end

local function take_off()
    while #undo > 0 do
        pcall(table.remove(undo))
    end
    worn.spec, worn.ctx, worn.file = nil, nil, nil
end

local function config_keeper()
    local before = {}
    later(function()
        for _, refused in ipairs(kept_config.give_back(before)) do
            warn("Failed to restore config " .. refused)
        end
    end)
    return function(config)
        if type(config) == "table" then
            kept_config.take(before, config)
        end
    end
end

local function add_workspace_rule_over_ours(rule)
    local ours = (_G._muda_workspace_rules or {})[rule.workspace]
    if not ours then
        return nil
    end
    later(function() hl.workspace_rule(ours) end)
    return hl.workspace_rule(rule)
end

local function rule_adder(kind, file)
    return function(rule, key)
        local over_ours = kind == "workspace" and add_workspace_rule_over_ours(rule)
        if over_ours then
            return over_ours
        end
        key = key or rule.name or rule.workspace
        local id     = key and table.concat({ kind, file, key }, ":")
        local handle = id and made_rules[id]
        if handle then
            handle:set_enabled(true)
        else
            handle = hl[kind .. "_rule"](rule)
            if id then
                made_rules[id] = handle
            end
        end
        if handle then
            later(function() handle:set_enabled(false) end)
        end
        return handle
    end
end

local function add_event(event, heard)
    local subscription = hl.on(event, heard)
    later(function() subscription:remove() end)
    return subscription
end

local function add_bind(key, action, flags, about)
    local bind = keymap.bind(key, action, flags, about)
    later(function() bind:remove() end)
    return bind
end

local function silence(bind)
    bind:set_enabled(false)
    later(function() bind:set_enabled(true) end)
end

local function shipped_binds_by_id()
    local by_id = {}
    for _, own in ipairs(_G._muda_keybinds or {}) do
        local id = keymap.id(own.key)
        by_id[id] = by_id[id] or {}
        table.insert(by_id[id], own.bind)
    end
    return by_id
end

local function context(style)
    local shipped = shipped_binds_by_id()
    local function binds_of(key)
        return shipped[keymap.id(key)] or {}
    end
    return {
        state              = {},
        look               = style.look,
        set_config         = config_keeper(),
        add_window_rule    = rule_adder("window", style.file),
        add_workspace_rule = rule_adder("workspace", style.file),
        add_layer_rule     = rule_adder("layer", style.file),
        bind               = add_bind,
        on                 = add_event,
        has_plugin         = function(name)
            for _, plugin in ipairs(hl.get_loaded_plugins()) do
                if plugin.name == name then
                    return true
                end
            end
            return false
        end,
        replace_bind       = function(key, ...)
            for _, bind in ipairs(binds_of(key)) do
                silence(bind)
            end
            return add_bind(key, ...)
        end,
        drop_binds         = function(keys)
            for _, key in ipairs(keys) do
                for _, bind in ipairs(binds_of(key)) do
                    local moved_by_user = bind.now ~= bind.key
                    if not moved_by_user then
                        silence(bind)
                    end
                end
            end
        end,
    }
end

local function play_animations(curves, moves)
    later(animations.restore_base)
    for _, curve in ipairs(curves) do
        hl.curve(curve.name, curve.spec)
    end
    for _, move in ipairs(moves) do
        animations.play(move)
    end
end

local function add_rules(add, rules)
    for i, rule in ipairs(rules or {}) do
        add(rule, rule.name or rule.workspace or "idx:" .. i)
    end
end

local function take_keys(ctx, which)
    local keys = require("hyprland.windows_keys")
    local list = keys.shared
    if which == "windows" then
        ctx.drop_binds(keys.tiling_keys_unknown_to_windows())
        list = function() return keys.windows(require("hyprland.snap"), require("hyprland.floating")) end
    end
    for _, key in ipairs(list()) do
        ctx.replace_bind(key[1], key[2], key[3], key[4])
    end
end

local function take_windows_loose(loose)
    local floating, snap, displays = require("hyprland.floating"), require("hyprland.snap"), require("hyprland.displays")
    later(function() floating.disable() end)
    later(function() snap.disable() end)
    later(function() floating.keep_places() end)
    later(function() displays.hold_unless_chosen(true) end)
    displays.hold_unless_chosen(false)
    floating.enable()
    snap.enable(loose)
    floating.settle()
end

local function put_on(style)
    worn = style
    local spec = style.spec
    if not spec then
        return
    end
    local ctx = context(style)
    style.ctx = ctx

    ctx.set_config(spec.config)
    if spec.curves or spec.animations then
        play_animations(spec.curves or {}, spec.animations or {})
    end
    add_rules(ctx.add_window_rule, spec.window_rules)
    add_rules(ctx.add_workspace_rule, spec.workspace_rules)
    add_rules(ctx.add_layer_rule, spec.layer_rules)
    for _, bind in ipairs(spec.keybinds or {}) do
        ctx.bind(bind.key, bind.action, bind.flags, bind.about)
    end
    if spec.keys then
        take_keys(ctx, spec.keys)
    end
    if spec.frame then
        later(frame.stop)
        frame.start(ctx, spec.frame, spec.glass)
    end
    if spec.loose_windows then
        take_windows_loose(spec.loose_windows)
    end
    if type(spec.undo) == "function" then
        later(function() spec.undo(ctx) end)
    end
    if type(spec.apply) == "function" then
        spec.apply(ctx)
    end
end

local function repaint()
    local spec, ctx = worn.spec, worn.ctx
    if spec.frame then
        frame.paint(ctx, spec.frame)
    end
    if spec.restyle then
        spec.restyle(ctx)
    end
end

decoration.on_change(function()
    if worn.spec then
        worn.ctx.set_config(worn.spec.config)
        repaint()
    end
end)

-- Hyprland stops an eval after 250 ms, a slow computer needs longer for a style; a reload has 1500 ms:
-- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/lua/LuaCaller.hpp#L36
local reading_config = true

local function was_too_slow(why)
    return not reading_config and tostring(why):find("execution timed out", 1, true) ~= nil
end

local function change(style)
    local before = { name = worn.name, fallback = worn.fallback, look = worn.look, file = worn.file, spec = worn.spec }
    take_off()
    local ok, why = pcall(put_on, style)
    if not ok then
        take_off()
        pcall(put_on, before)
    end
    return ok, why
end

local function apply(name, fallback, look)
    if fallback == "" then
        fallback = nil
    end
    if not is_safe_name(name) then
        return false, "invalid profile name"
    elseif fallback ~= nil and not is_safe_name(fallback) then
        return false, "invalid fallback profile name"
    end

    local style = { name = name, fallback = fallback, look = clean_look(look), file = file_of(name, fallback) }
    if same_style(worn, style) then
        if same_look(worn.look, style.look) then
            return true
        end
        -- Taking the style off and on would tile every window
        if worn.spec and (worn.spec.frame or worn.spec.restyle) then
            worn.look, worn.ctx.look = style.look, style.look
            repaint()
            save(worn)
            return true
        end
    end

    if style.file then
        local why
        style.spec, why = read_spec(style.file)
        if not style.spec then
            return false, why
        end
    end

    local ok, why = decoration.with_full_effects(function() return change(style) end)
    if ok then
        save(style)
        return true
    elseif was_too_slow(why) then
        save(style)
        hl.exec_cmd("hyprctl reload")
        return true
    end
    return false, tostring(why)
end

local function reset()
    return apply(DEFAULT_PROFILE)
end

local function wear_again_after_reload()
    local kept = files.read(state_path())
    local name = is_safe_name(kept.name) and kept.name or DEFAULT_PROFILE
    if name == DEFAULT_PROFILE then
        return
    end
    local ok, why = apply(name, is_safe_name(kept.fallback) and kept.fallback or nil, kept.look)
    if not ok then
        warn("Failed to restore Hyprland profile " .. name .. ": " .. tostring(why))
    end
end

wear_again_after_reload()
reading_config = false

return {
    apply   = apply,
    reset   = reset,
    current = function() return worn.name end,
}
