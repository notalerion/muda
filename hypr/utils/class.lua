-- SPDX-License-Identifier: GPL-3.0-or-later
local M = {}

-- For `match.class` of a rule, which Hyprland reads as a regular expression
function M.exactly(class)
    return "^(" .. class:gsub("[%^%$%(%)%.%[%]%*%+%?{}|\\]", "\\%0") .. ")$"
end

return M
