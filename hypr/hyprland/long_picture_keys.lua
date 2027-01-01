-- SPDX-License-Identifier: GPL-3.0-or-later
-- While the card of a long picture stands (shell/modules/overlays/LongPictureCard.qml) Enter ends it and Escape drops it; the program
-- that is scrolled keeps every other key. The card goes with the shell, and so do these.
-- From: capture_wait.lua

local CARD = "muda-long-picture"
local KEYS = {
    Return   = "long-done",
    KP_Enter = "long-done",
    Escape   = "long-drop",
}

local held = {}

local function drop()
    for _, key in ipairs(held) do key:remove() end
    held = {}
end

local function hold()
    drop()
    for key, order in pairs(KEYS) do
        held[#held + 1] = hl.bind(key, hl.dsp.event("muda-shell>>capture>>" .. order), { description = "muda: ends a long picture" })
    end
end

hl.on("layer.opened", function(layer)
    if layer and layer.namespace == CARD then hold() end
end)

hl.on("layer.closed", function(layer)
    if layer and layer.namespace == CARD then drop() end
end)
