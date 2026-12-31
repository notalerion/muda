// SPDX-License-Identifier: GPL-3.0-or-later
// All that a style says about the icons of the desktop, their menu and their questions.
// New: looked at modules/twins/kit/Look.qml, which reads the files of a profile and is for programs outside the shell
import QtQuick
import qs.pieces

QtObject {
    id: root

    property string font: "Noto Sans"
    property bool capitals: false
    property color fg: "#ffffff"
    property color soft: Qt.alpha(root.fg, 0.7)
    property color accent: "#8aadf4"
    property color accentHover: Qt.alpha(root.accent, 0.9)
    property color accentPressed: Qt.alpha(root.accent, 0.8)
    property color accentInk: Tint.textOn(root.accent)
    property color shadow: "#61161616"
    property int radius: 16
    property int plateRadius: 10

    property color mark: root.accent
    property int tileRadius: 12
    property color name: "#ffffff"
    property color nameShadow: "#cc000000"
    property color badge: "#f3f3f3"
    property color badgeBorder: "#80000000"
    property color arrow: "#0067c0"
    property Component picture: null

    // One plain list in the menu; without it buttons, pictures and "Show more options"
    property bool oneList: true
    property color pane: "#202020"
    property color border: "#404040"
    property color hint: root.soft
    property color off: Qt.alpha(root.fg, 0.36)
    property color line: root.border
    property color plate: root.border
    property color platePressed: root.plate
    property int rowHeight: 34
    property color sign: root.fg
    property color signBack: root.pane
    property int menuIn: 250
    property int fade: 83
    property var enterCurve: [0, 0, 0, 1, 1, 1]

    property color card: Qt.alpha(root.pane, 1)
    property color cardBorder: root.border
    property color foot: Qt.tint(root.card, Qt.alpha(root.border, 0.4))
    property color sheet: root.card
    property color field: root.foot
    property color fieldBorder: root.border
    property color chosen: root.plate
    property color button: root.card
    property color buttonHover: root.plate
    property color buttonPressed: root.plate
    property color buttonBorder: root.border
    property color notice: root.card
    property color noticeBorder: root.border
}
