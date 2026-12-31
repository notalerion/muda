// SPDX-License-Identifier: GPL-3.0-or-later
// The look of the style in use for every part of the window, and the few sizes that follow from it
pragma Singleton

import QtQuick

Look {
    readonly property int edge: borders ? 1 : 0

    function corner(height: real): real {
        return Math.min(shape.button, height / 2);
    }
}
