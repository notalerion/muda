-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- Live Hyprland profile loader and reverser.
-- Applies hypr/profiles/<name>.lua (gaps, borders, decoration, animations,
-- rules, keybinds, optional title bars) live and restores base settings on switch.

local json       = require("utils.json")
local animations = require("hyprland.animations")
local decoration = require("hyprland.decoration")
local keymap     = require("hyprland.keymap")
local frame      = require("hyprland.frame")

local DEFAULT_PROFILE = "default"

local DEFAULT_LOOK = {
    mode         = "dark",
    accent       = "#4CC2FF",
    accent_frame = false,
}

local active = {
    name               = DEFAULT_PROFILE,
    fallback           = nil,
    look               = { mode = DEFAULT_LOOK.mode, accent = DEFAULT_LOOK.accent, accent_frame = DEFAULT_LOOK.accent_frame },
    resolved_file      = nil,
    spec               = nil,
    ctx                = nil,
    saved_config       = {},
    touched_animations = false,
    rules              = {},
    replaced_rules     = {},
    keybinds           = {},
    replaced_binds     = {},
    shipped_binds      = {},
    subscriptions      = {},
}

-- What the style draws windows with beyond colours (services/accent.qml "glass"); absent: as the style ships
local EXTRAS = { "blur", "clear", "softness", "fade", "corners", "border", "shadow", "ramp" }

local function normalize_look(look)
    local out = {
        mode         = DEFAULT_LOOK.mode,
        accent       = DEFAULT_LOOK.accent,
        accent_frame = false,
        tint         = 0,
    }
    if type(look) == "table" then
        if look.mode == "light" or look.mode == "dark" then
            out.mode = look.mode
        end
        if type(look.accent) == "string" and look.accent:match("^#%x%x%x%x%x%x$") then
            out.accent = look.accent
        end
        if look.accent_frame == true then
            out.accent_frame = true
        end
        if type(look.tint) == "number" then
            out.tint = math.max(0, math.min(100, math.floor(look.tint)))
        end
        for _, key in ipairs(EXTRAS) do
            out[key] = look[key]
        end
    end
    return out
end

local function look_equal(a, b)
    if a == b then
        return true
    end
    if type(a) ~= "table" or type(b) ~= "table" then
        return false
    end
    for _, key in ipairs(EXTRAS) do
        if a[key] ~= b[key] then
            return false
        end
    end
    return a.mode == b.mode
        and a.accent == b.accent
        and (a.accent_frame == true) == (b.accent_frame == true)
        and (a.tint or 0) == (b.tint or 0)
end

-- Reuse rule handles per (resolved_file, kind, key) so repeated switches
-- toggle existing handles instead of leaking disabled rules.
local rule_cache = {
    window    = {},
    workspace = {},
    layer     = {},
}

local function is_safe_name(name)
    return type(name) == "string" and name:match("^[a-zA-Z0-9_%-]+$") ~= nil
end

local function file_exists(path)
    local f = io.open(path, "r")
    if not f then
        return false
    end
    f:close()
    return true
end

local function profiles_dir()
    if type(_G.MUDA_HYPR_PROFILES_DIR) == "string" and _G.MUDA_HYPR_PROFILES_DIR ~= "" then
        return _G.MUDA_HYPR_PROFILES_DIR
    end
    local src = debug.getinfo(1, "S").source
    local hypr_root = src and src:match("^@(.+)/hyprland/[^/]+$") or nil
    if hypr_root then
        return hypr_root .. "/profiles"
    end
    local home = os.getenv("HOME") or ""
    return home .. "/.config/hypr/profiles"
end

local function state_file_path()
    local override = os.getenv("MUDA_HYPR_PROFILE_STATE")
    if override and override ~= "" then
        return override
    end
    if type(_G.MUDA_HYPR_PROFILE_STATE) == "string" and _G.MUDA_HYPR_PROFILE_STATE ~= "" then
        return _G.MUDA_HYPR_PROFILE_STATE
    end

    local runtime_dir = os.getenv("XDG_RUNTIME_DIR")
    local his         = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
    if runtime_dir and runtime_dir ~= "" then
        if his and his ~= "" then
            return runtime_dir .. "/hypr/" .. his .. "/muda-profile.json"
        end
        return runtime_dir .. "/muda-profile.json"
    end

    return "/tmp/muda-profile.json"
end

local function deep_copy(val, seen)
    if type(val) ~= "table" then
        return val
    end
    seen = seen or {}
    if seen[val] then
        return seen[val]
    end
    local copy = {}
    seen[val] = copy
    for k, v in pairs(val) do
        copy[deep_copy(k, seen)] = deep_copy(v, seen)
    end
    return copy
end

local function save_state()
    local path = state_file_path()
    local payload = { name = active.name }
    if active.fallback and active.fallback ~= "" then
        payload.fallback = active.fallback
    end
    if type(active.look) == "table" then
        payload.look = {
            mode         = active.look.mode,
            accent       = active.look.accent,
            accent_frame = active.look.accent_frame == true,
            tint         = active.look.tint,
        }
        for _, key in ipairs(EXTRAS) do
            payload.look[key] = active.look[key]
        end
    end

    local ok, encoded = pcall(json.encode, payload)
    if not ok then
        return false
    end

    local tmp = path .. ".tmp"
    local f = io.open(tmp, "w")
    if f then
        f:write(encoded)
        f:close()
        if os.rename(tmp, path) then
            return true
        end
        os.remove(tmp)
    end

    f = io.open(path, "w")
    if not f then
        return false
    end
    f:write(encoded)
    f:close()
    return true
end

local function read_saved_state()
    local path = state_file_path()
    local f = io.open(path, "r")
    if not f then
        return nil, nil
    end
    local content = f:read("*a")
    f:close()
    if not content or content == "" then
        return nil, nil
    end

    local ok, decoded = pcall(json.decode, content)
    if not ok or type(decoded) ~= "table" then
        return nil, nil
    end

    local name = is_safe_name(decoded.name) and decoded.name or nil
    local fallback = is_safe_name(decoded.fallback) and decoded.fallback or nil
    local look = type(decoded.look) == "table" and normalize_look(decoded.look) or nil
    return name, fallback, look
end

local function is_composite_leaf(tbl)
    if tbl[1] ~= nil then
        return true
    end
    return tbl.colors ~= nil
        or tbl.top ~= nil or tbl.right ~= nil or tbl.bottom ~= nil or tbl.left ~= nil
        or (tbl.x ~= nil and tbl.y ~= nil)
end

local function collect_config_leaves(tbl, prefix, out)
    for k, v in pairs(tbl) do
        local key = prefix ~= "" and (prefix .. "." .. tostring(k)) or tostring(k)
        if type(v) ~= "table" then
            out[#out + 1] = { key = key, value = v }
        else
            local existing, err = nil, nil
            if hl.get_config then
                existing, err = hl.get_config(key)
            end
            if (err == nil and existing ~= nil) or is_composite_leaf(v) or next(v) == nil then
                out[#out + 1] = { key = key, value = v }
            else
                collect_config_leaves(v, key, out)
            end
        end
    end
end

local function set_nested(root, dotted_key, val)
    local parts = {}
    for part in dotted_key:gmatch("[^%.]+") do
        parts[#parts + 1] = part
    end
    local node = root
    for i = 1, #parts - 1 do
        local p = parts[i]
        if type(node[p]) ~= "table" then
            node[p] = {}
        end
        node = node[p]
    end
    node[parts[#parts]] = deep_copy(val)
end

local function apply_tracked_config(cfg)
    if type(cfg) ~= "table" then
        return
    end

    local leaves = {}
    collect_config_leaves(cfg, "", leaves)
    for _, item in ipairs(leaves) do
        if active.saved_config[item.key] == nil and hl.get_config then
            local cur, err = hl.get_config(item.key)
            if err == nil and cur ~= nil then
                active.saved_config[item.key] = deep_copy(cur)
            end
        end
    end

    hl.config(cfg)
end

local function has_plugin(plugin_name)
    if type(plugin_name) ~= "string" or plugin_name == "" then
        return false
    end
    if not hl.get_loaded_plugins then
        return false
    end
    for _, plugin in ipairs(hl.get_loaded_plugins() or {}) do
        if plugin and plugin.name == plugin_name then
            return true
        end
    end
    return false
end

local function add_tracked_rule(kind, rule_spec, cache_suffix)
    local creator = kind == "window" and hl.window_rule
        or kind == "workspace" and hl.workspace_rule
        or kind == "layer" and hl.layer_rule
    if not creator then
        return nil
    end

    -- Hyprland has one rule for each selector: the one of the style takes the place of ours (rules.lua)
    local own = kind == "workspace" and (_G._muda_workspace_rules or {})[rule_spec.workspace] or nil
    if own then
        active.replaced_rules[#active.replaced_rules + 1] = own
        return creator(rule_spec)
    end

    local cache_key = nil
    if active.resolved_file and cache_suffix ~= nil then
        cache_key = active.resolved_file .. ":" .. tostring(cache_suffix)
    end

    local handle = cache_key and rule_cache[kind][cache_key] or nil
    if handle and handle.set_enabled then
        handle:set_enabled(true)
    else
        handle = creator(rule_spec)
        if cache_key and handle then
            rule_cache[kind][cache_key] = handle
        end
    end

    if handle then
        active.rules[#active.rules + 1] = handle
    end
    return handle
end

local function add_tracked_bind(key, action, flags, about)
    if not hl.bind then
        return nil
    end
    local kb = keymap.bind(key, action, flags, about)
    active.keybinds[#active.keybinds + 1] = kb
    return kb
end

local function silence(bind)
    bind:set_enabled(false)
    active.replaced_binds[#active.replaced_binds + 1] = bind
end

local function shipped_binds_by_id()
    local by_id = {}
    for _, own in ipairs(_G._muda_keybinds or {}) do
        if own.bind and own.bind.set_enabled then
            local id = keymap.id(own.key)
            by_id[id] = by_id[id] or {}
            table.insert(by_id[id], own.bind)
        end
    end
    return by_id
end

local function shipped_binds(key)
    return active.shipped_binds[keymap.id(key)] or {}
end

local function replace_tracked_bind(key, action, flags, about)
    for _, bind in ipairs(shipped_binds(key)) do
        silence(bind)
    end
    return add_tracked_bind(key, action, flags, about)
end

local function drop_binds_until_undo(keys)
    for _, key in ipairs(keys) do
        for _, bind in ipairs(shipped_binds(key)) do
            local moved_by_user = bind.now ~= bind.key
            if not moved_by_user then
                silence(bind)
            end
        end
    end
end

local function add_tracked_event(event, cb)
    if not hl.on then
        return nil
    end
    local sub = hl.on(event, cb)
    if sub then
        active.subscriptions[#active.subscriptions + 1] = sub
    end
    return sub
end

local function take_windows_loose(ctx, loose)
    require("hyprland.displays").hold_unless_chosen(false)
    require("hyprland.floating").enable(ctx)
    require("hyprland.snap").enable(ctx, loose)
end

local function give_windows_back()
    local floating = require("hyprland.floating")
    require("hyprland.displays").hold_unless_chosen(true)
    floating.keep_places()
    require("hyprland.snap").disable()
    floating.disable()
end

local function take_keys(which)
    local keys = require("hyprland.windows_keys")
    local list = keys.shared
    if which == "windows" then
        drop_binds_until_undo(keys.tiling_keys_unknown_to_windows())
        list = function() return keys.windows(require("hyprland.snap"), require("hyprland.floating")) end
    end
    for _, key in ipairs(list()) do
        replace_tracked_bind(key[1], key[2], key[3], key[4])
    end
end

local function repaint(spec, ctx)
    if spec.frame then
        frame.paint(ctx, spec.frame)
    end
    if spec.restyle then
        spec.restyle(ctx)
    end
end

decoration.on_change(function()
    if active.spec then
        apply_tracked_config(active.spec.config)
        repaint(active.spec, active.ctx)
    end
end)

local function undo_active()
    local spec = active.spec or {}
    if type(spec.undo) == "function" then
        pcall(spec.undo, active.ctx)
    end
    if spec.loose_windows then
        pcall(give_windows_back)
    end
    if spec.frame then
        pcall(frame.stop)
    end

    for _, sub in ipairs(active.subscriptions) do
        if sub and sub.remove then
            pcall(sub.remove, sub)
        end
    end
    active.subscriptions = {}

    for _, kb in ipairs(active.keybinds) do
        if kb then
            if kb.remove then
                pcall(kb.remove, kb)
            elseif kb.unbind then
                pcall(kb.unbind, kb)
            elseif kb.set_enabled then
                pcall(kb.set_enabled, kb, false)
            end
        end
    end
    active.keybinds = {}

    for _, kb in ipairs(active.replaced_binds) do
        pcall(kb.set_enabled, kb, true)
    end
    active.replaced_binds = {}

    for _, handle in ipairs(active.rules) do
        if handle and handle.set_enabled then
            pcall(handle.set_enabled, handle, false)
        end
    end
    active.rules = {}

    for _, rule in ipairs(active.replaced_rules) do
        pcall(hl.workspace_rule, rule)
    end
    active.replaced_rules = {}

    if active.touched_animations then
        if animations and animations.restore_base then
            pcall(animations.restore_base)
        elseif animations and animations.apply_defaults then
            pcall(animations.apply_defaults)
        end
        active.touched_animations = false
    end

    if next(active.saved_config) ~= nil then
        local saved = active.saved_config
        active.saved_config = {}

        local restore_tbl = {}
        for dotted_key, val in pairs(saved) do
            set_nested(restore_tbl, dotted_key, val)
        end

        local ok = pcall(hl.config, restore_tbl)
        if not ok then
            -- Fall back to per-key restore so one rejected key does not block the rest.
            for dotted_key, val in pairs(saved) do
                local single = {}
                set_nested(single, dotted_key, val)
                local key_ok, key_err = pcall(hl.config, single)
                if not key_ok and hl.notification and hl.notification.create then
                    hl.notification.create({
                        text    = "Failed to restore config " .. dotted_key .. ": " .. tostring(key_err),
                        timeout = 5000,
                        icon    = "warning",
                    })
                end
            end
        end
    end

    active.spec          = nil
    active.ctx           = nil
    active.resolved_file = nil
end

local function resolve_profile_file(name, fallback)
    local dir = profiles_dir()
    local direct = dir .. "/" .. name .. ".lua"
    if file_exists(direct) then
        return direct
    end
    if fallback and fallback ~= "" and fallback ~= name then
        local fb = dir .. "/" .. fallback .. ".lua"
        if file_exists(fb) then
            return fb
        end
    end
    return nil
end

local function load_profile_spec(path)
    if not path then
        return true, nil
    end
    local ok, spec = pcall(dofile, path)
    if not ok then
        return false, "failed to load profile " .. path .. ": " .. tostring(spec)
    end
    if type(spec) ~= "table" then
        return false, "profile " .. path .. " must return a table"
    end
    return true, spec
end

local function apply_spec(resolved_file, spec, look)
    active.resolved_file = resolved_file
    active.spec          = spec
    active.shipped_binds = shipped_binds_by_id()
    active.ctx           = {
        state              = {},
        look               = normalize_look(look),
        has_plugin         = has_plugin,
        set_config         = apply_tracked_config,
        add_window_rule    = function(rule, key) return add_tracked_rule("window", rule, key or rule.name) end,
        add_workspace_rule = function(rule, key) return add_tracked_rule("workspace", rule, key or rule.workspace) end,
        add_layer_rule     = function(rule, key) return add_tracked_rule("layer", rule, key or rule.name) end,
        bind               = add_tracked_bind,
        replace_bind       = replace_tracked_bind,
        drop_binds         = drop_binds_until_undo,
        on                 = add_tracked_event,
    }

    if not spec then
        return true
    end

    if spec.config then
        apply_tracked_config(spec.config)
    end

    if spec.curves or spec.animations then
        active.touched_animations = true
        for _, c in ipairs(spec.curves or {}) do
            hl.curve(c.name, c.spec)
        end
        for _, a in ipairs(spec.animations or {}) do
            animations.play(a)
        end
    end

    for i, rule in ipairs(spec.window_rules or {}) do
        add_tracked_rule("window", rule, rule.name or ("idx:" .. i))
    end
    for i, rule in ipairs(spec.workspace_rules or {}) do
        add_tracked_rule("workspace", rule, rule.workspace or ("idx:" .. i))
    end
    for i, rule in ipairs(spec.layer_rules or {}) do
        add_tracked_rule("layer", rule, rule.name or ("idx:" .. i))
    end

    for _, bind in ipairs(spec.keybinds or {}) do
        add_tracked_bind(bind.key, bind.action, bind.flags, bind.about)
    end

    if spec.loose_windows then
        take_windows_loose(active.ctx, spec.loose_windows)
    end
    if spec.keys then
        take_keys(spec.keys)
    end
    if spec.frame then
        frame.start(active.ctx, spec.frame, spec.glass)
    end
    if spec.loose_windows then
        require("hyprland.floating").settle()
    end

    if type(spec.apply) == "function" then
        spec.apply(active.ctx)
    end

    return true
end

-- Hyprland stops an eval after 250 ms, a slow computer needs longer for a style; a reload has 1500 ms:
-- https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/config/lua/LuaCaller.hpp#L36
local reading_config = true

local function apply(name, fallback, look)
    if not is_safe_name(name) then
        return false, "invalid profile name"
    end
    if fallback ~= nil and fallback ~= "" and not is_safe_name(fallback) then
        return false, "invalid fallback profile name"
    end
    if fallback == "" then
        fallback = nil
    end

    local next_look = normalize_look(look)
    local resolved_file = resolve_profile_file(name, fallback)

    -- Idempotent no-op if already active with the same resolved file and look.
    if active.name == name
        and active.fallback == fallback
        and active.resolved_file == resolved_file
        and look_equal(active.look, next_look) then
        return true
    end

    -- Only dark, light or accent changed: repaint. Taking the style off and on would tile every window
    if active.name == name
        and active.fallback == fallback
        and active.resolved_file == resolved_file
        and active.spec and (active.spec.frame or active.spec.restyle) then
        active.ctx.look = next_look
        repaint(active.spec, active.ctx)
        active.look = next_look
        save_state()
        return true
    end

    -- Load and validate the target file before touching live compositor state.
    local loaded_ok, spec_or_err = load_profile_spec(resolved_file)
    if not loaded_ok then
        return false, spec_or_err
    end

    local prev_name     = active.name
    local prev_fallback = active.fallback
    local prev_look     = active.look
    local prev_file     = active.resolved_file
    local prev_spec     = active.spec

    local ok, err = decoration.with_full_effects(function()
        undo_active()
        local done, why = pcall(apply_spec, resolved_file, spec_or_err, next_look)
        if not done then
            undo_active()
            if prev_spec then
                pcall(apply_spec, prev_file, prev_spec, prev_look)
            end
        end
        return done, why
    end)
    local needs_reload = not ok and not reading_config and tostring(err):find("execution timed out", 1, true) ~= nil
    if not ok and not needs_reload then
        active.name     = prev_name
        active.fallback = prev_fallback
        active.look     = prev_look
        return false, tostring(err)
    end

    active.name     = name
    active.fallback = fallback
    active.look     = next_look
    save_state()
    if needs_reload then
        hl.exec_cmd("hyprctl reload")
    end
    return true
end

local function reset()
    return apply(DEFAULT_PROFILE, nil, DEFAULT_LOOK)
end

local function current()
    return active.name
end

-- Restore persisted profile on Hyprland config reload (no-op for default/fresh session).
local saved_name, saved_fallback, saved_look = read_saved_state()
if saved_name and saved_name ~= DEFAULT_PROFILE then
    local ok, err = apply(saved_name, saved_fallback, saved_look)
    if not ok and hl.notification and hl.notification.create then
        hl.notification.create({
            text    = "Failed to restore Hyprland profile " .. saved_name .. ": " .. tostring(err),
            timeout = 5000,
            icon    = "warning",
        })
    end
end

reading_config = false

return {
    apply   = apply,
    reset   = reset,
    current = current,
}
