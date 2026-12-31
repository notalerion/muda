// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <hyprland/src/desktop/DesktopTypes.hpp>
#include <hyprland/src/helpers/math/Math.hpp>

namespace Flight {
    bool leave(const PHLWINDOW& window, const CBox& button);
    bool come(const PHLWINDOW& window, const CBox& button);
    void endAll();
}
