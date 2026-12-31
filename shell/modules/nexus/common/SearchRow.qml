// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the search of fonts/FontsPage.qml and at TextFieldRow.qml
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components.controls

Item {
    id: root

    property string label
    property string placeholderText
    property string text
    readonly property string value: ""

    signal valueEdited(value: string)

    onValueEdited: value => root.text = value
    Layout.fillWidth: true
    implicitHeight: kitLoader.used ? kitLoader.implicitHeight : bar.implicitHeight + Tokens.spacing.medium * 2

    KitLoader {
        id: kitLoader

        row: root
        name: "TextFieldRow"
    }

    SearchBar {
        id: bar

        visible: !kitLoader.used
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        placeholderText: root.placeholderText
        onTextChanged: root.text = bar.text
    }
}
