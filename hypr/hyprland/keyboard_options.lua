-- SPDX-License-Identifier: GPL-3.0-or-later
-- input.kb_options is one line for several: each takes out and puts in only its own.

local M = {}

function M.replace(is_own, wanted)
    local before = tostring(hl.get_config("input.kb_options") or "")
    local out = {}
    for option in before:gmatch("[^,%s]+") do
        if not is_own(option) then out[#out + 1] = option end
    end
    out[#out + 1] = wanted
    local options = table.concat(out, ",")
    if options ~= before then
        hl.config({ input = { kb_options = options } })
    end
end

return M
