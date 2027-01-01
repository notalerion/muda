// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Popup of Qt Quick Controls, which takes the keyboard from the row that it belongs to
.pragma library

// What scrolls with the page around an item. An open list hangs there: Qt gives the mouse nothing of an item that lies outside
// of a parent further up, https://code.qt.io/cgit/qt/qtdeclarative.git/tree/src/quick/items/qquickitem.cpp (effectivelyClipsEventHandlingChildren)
function around(item) {
    let sheet = item;
    while (sheet.parent && sheet.parent.contentItem !== sheet)
        sheet = sheet.parent;
    return sheet;
}
