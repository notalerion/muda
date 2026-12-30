// SPDX-License-Identifier: GPL-3.0-or-later
// Colours of the "Night city" widgets: the one chosen, its partner, and the ground
import QtQuick

QtObject {
    property string tone: "yellow"
    readonly property color main: ({ yellow: "#fcee0a", red: "#ff3b4e", cyan: "#02d7f2" })[tone] ?? "#fcee0a"
    readonly property color second: tone === "cyan" ? "#ff3b4e" : "#02d7f2"
    readonly property color ground: "#d90b0b12"
    readonly property color dim: Qt.alpha(main, 0.25)
}
