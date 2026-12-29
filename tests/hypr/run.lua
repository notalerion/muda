#!/usr/bin/env lua5.4
-- Run all Hyprland Lua tests: lua5.4 tests/hypr/run.lua

local script = debug.getinfo(1, "S").source:sub(2)
local test_dir = script:match("^(.*)/[^/]+$") or "."
local repo_root = test_dir:match("^(.*)/tests/hypr$")
    or (test_dir == "tests/hypr" and ".")
    or (test_dir == "hypr" and "..")
    or (test_dir == "." and "../..")
    or "."

package.path = table.concat({
    test_dir .. "/?.lua",
    repo_root .. "/hypr/?.lua",
    package.path,
}, ";")

-- hypr/variables.lua requires scheme.current, which hyprland.lua copies at runtime.
package.preload["scheme.current"] = function()
    return require("scheme.default")
end

local passed = 0
local failed = 0

local t = {}

function t.ok(cond, msg)
    if not cond then
        error(msg or "assertion failed", 2)
    end
end

function t.eq(actual, expected, msg)
    if actual ~= expected then
        local label = msg and (msg .. ": ") or ""
        error(string.format("%sexpected %s, got %s", label, tostring(expected), tostring(actual)), 2)
    end
end

function t.case(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        io.write("PASS  " .. name .. "\n")
    else
        failed = failed + 1
        io.write("FAIL  " .. name .. "\n  " .. tostring(err) .. "\n")
    end
end

local suites = {
    (require("test_functions")),
    (require("test_minimize")),
    (require("test_profiles")),
    (require("test_snap")),
    (require("test_floating")),
    (require("test_window_menu")),
    (require("test_icons")),
}

for _, suite in ipairs(suites) do
    suite.run(t)
end

io.write(string.format("\n%d passed, %d failed\n", passed, failed))
if failed > 0 then
    os.exit(1)
end
