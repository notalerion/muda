// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the three grids of Key that Keypad and Converter had
// Keys by their names in kinds.js, filling the place they get
import QtQuick
import "kinds.js" as Kinds

Grid {
    id: root

    property var ui: null
    property var keys: []
    property int digits: 16
    property int size: 0
    property string point: "."
    property string lit: ""
    property var held: []
    property var can: key => true
    readonly property int rowCount: Math.max(1, Math.ceil(root.keys.length / root.columns))

    signal pressed(key: string)

    spacing: 2

    Repeater {
        model: root.keys.length

        Key {
            required property int index
            readonly property string key: root.keys[index] ?? ""
            readonly property var face: Kinds.faceOf(key)

            ui: root.ui
            width: (root.width - root.spacing * (root.columns - 1)) / root.columns
            height: (root.height - root.spacing * (root.rowCount - 1)) / root.rowCount
            opacity: face.t === "" ? 0 : pressure
            number: face.num ?? false
            main: face.main ?? false
            checked: root.held.includes(key)
            size: root.size || (face.digit ? root.digits : face.size ?? 16)
            text: key === "." ? root.point : face.t ?? ""
            serif: face.serif ?? false
            before: face.b ?? ""
            sup: face.sup ?? ""
            icon: face.i ?? ""
            lit: root.lit !== "" && root.lit === key
            enabled: face.t !== "" && root.can(key)
            onClicked: root.pressed(key)
        }
    }
}
