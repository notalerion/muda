// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Caelestia.Config
import qs.components
import qs.modules.nexus

// An icon by its Material name: the drawing of the style, else Material's own
Item {
    id: root

    property string name: ""
    property color color: Look.fg
    property real size: 20

    implicitWidth: root.size
    implicitHeight: root.size

    Loader {
        id: own

        anchors.centerIn: parent
        active: Look.kit !== null && root.name !== ""
        source: SettingsKit.kitDir === "" ? "" : `${SettingsKit.kitDir}/SettingsIcon.qml`

        Binding {
            target: own.item
            property: "name"
            // The dotted set has fewer drawings
            value: Look.nothing && root.name === "shield" ? "security" : Look.nothing && /^(night_light|brightness)$/.test(root.name) ? "" : SettingsKit.icon(root.name) || root.name
        }
        Binding {
            target: own.item
            property: "color"
            value: root.color
        }
        Binding {
            target: own.item
            property: "size"
            value: root.size
        }
    }
    MaterialIcon {
        anchors.centerIn: parent
        visible: !Look.kit
        text: !visible ? "" : root.name === "chevron_down" ? "keyboard_arrow_down" : root.name === "night_light" ? "dark_mode" : root.name === "brightness" ? "light_mode" : root.name
        color: root.color
        fontStyle: Tokens.font.icon.size(root.size * 0.75).build()
    }
}
