// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Label {
    wrapMode: Text.Wrap
    visible: text !== ""
    color: page?.kit?.dark ? "#ff99a4" : "#c42b1c" // WinUI SystemFillColorCritical
}
