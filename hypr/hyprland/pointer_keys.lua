-- SPDX-License-Identifier: GPL-3.0-or-later
-- The pointer by keys: the number pad while Num Lock is off, or letters for a keyboard without one, lent and given
-- back by a shortcut. Here the keys are heard; the shell moves and presses (shell/services/PointerKeys.qml).
-- New: looked at xkb, whose MouseKeys need an X server, and at a submap, which takes every other shortcut away.

local files = require("utils.files")
local send  = require("utils.events").tell

local M = {}

local NUM_LOCK  = 77
local RELEASED  = 0
local SETTLE_MS = 20
local PACES     = { [37] = "fast", [105] = "fast", [50] = "slow", [62] = "slow" }
local MODS      = { "", "SHIFT + ", "CTRL + " }

local WAYS = {
    ["7"] = { -1, -1 }, ["8"] = { 0, -1 }, ["9"] = { 1, -1 },
    ["4"] = { -1, 0 },                     ["6"] = { 1, 0 },
    ["1"] = { -1, 1 },  ["2"] = { 0, 1 },  ["3"] = { 1, 1 },
}
local PRESSES = {
    ["5"] = "click", ["+"] = "double", ["0"] = "hold", ["."] = "drop",
    ["/"] = "left", ["*"] = "middle", ["-"] = "right",
}

local NUMBER_PAD = {
    [79] = "7", [80] = "8", [81] = "9", [83] = "4", [84] = "5", [85] = "6", [87] = "1", [88] = "2", [89] = "3",
    [90] = "0", [91] = ".", [86] = "+", [106] = "/", [63] = "*", [82] = "-",
}
local LETTERS_ON_A_US_KEYBOARD = {
    [16] = "7", [17] = "8", [18] = "9", [30] = "4", [31] = "5", [32] = "6", [44] = "1", [45] = "2", [46] = "3",
    [58] = "0", [60] = ".", [59] = "+", [19] = "/", [33] = "-",
}

local on, letters = false, false
local lent, numbers = false, false
local binds, listener = {}, nil
local going, paces, num_locks = {}, {}, {}
local told_way = "0,0,usual"

local function sign(n)
    return n > 0 and 1 or n < 0 and -1 or 0
end

local function steer()
    local x, y = 0, 0
    for _, way in pairs(going) do
        x, y = x + way[1], y + way[2]
    end
    local held = {}
    for _, pace in pairs(paces) do held[pace] = true end
    local way = string.format("%d,%d,%s", sign(x), sign(y), held.fast and "fast" or held.slow and "slow" or "usual")
    if way ~= told_way then
        told_way = way
        send("pointerWay", way)
    end
end

function M.moves()
    if letters then return on and lent end
    return on and not numbers
end

function M.tell()
    send("pointerMoves", tostring(M.moves()))
end

local function settle()
    local now = M.moves()
    for _, bind in ipairs(binds) do bind:set_enabled(now) end
    if not now then
        going = {}
        steer()
    end
    M.tell()
end

local function read_num_lock()
    for _, device in ipairs(hl.get_devices()) do
        if device.num_lock ~= nil then
            local before = num_locks[device.name]
            if before == nil and device.main or before ~= nil and before ~= device.num_lock then
                numbers = device.num_lock
            end
            num_locks[device.name] = device.num_lock
        end
    end
end

local function num_lock_pressed()
    hl.timer(function()
        if not on then return end
        read_num_lock()
        settle()
    end, { timeout = SETTLE_MS, type = "oneshot" })
end

local function on_key(code, _, state)
    if code == NUM_LOCK then num_lock_pressed() end
    if PACES[code] then
        paces[code] = state ~= RELEASED and PACES[code] or nil
        steer()
    elseif state == RELEASED and going[code] then
        going[code] = nil
        steer()
    end
end

local function pressed(code, key)
    if WAYS[key] then
        going[code] = WAYS[key]
        steer()
    else
        send("pointerPress", PRESSES[key])
    end
end

local function let_go_of_the_keys()
    for _, bind in ipairs(binds) do bind:remove() end
    if listener then listener:remove() end
    binds, listener = {}, nil
    going, paces, num_locks = {}, {}, {}
    lent, numbers = false, false
    steer()
end

function M.set(wanted, with_letters, lend)
    let_go_of_the_keys()
    on, letters, lent = wanted == true, with_letters == true, lend == true
    if on then
        listener = hl.on("input.keyboard.key", on_key)
        for code, key in pairs(letters and LETTERS_ON_A_US_KEYBOARD or NUMBER_PAD) do
            for _, mods in ipairs(MODS) do
                binds[#binds + 1] = hl.bind(mods .. "code:" .. code, function() pressed(code, key) end,
                    { description = "muda: the pointer by keys" })
            end
        end
        read_num_lock()
    end
    settle()
end

function M.toggle()
    if on and letters then
        lent = not lent
        settle()
    else
        send("pointerKeysAsked", "")
    end
end

function M.start()
    local kept = files.read(files.lasting("pointer-keys.json"))
    if kept.on == true then M.set(true, kept.letters) end
end

return M
