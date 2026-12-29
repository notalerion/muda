// SPDX-License-Identifier: GPL-3.0-or-later
// The one open menu or flyout of all taskbars: opening another closes it
pragma Singleton

import Quickshell

Singleton {
    property var current: null
}
