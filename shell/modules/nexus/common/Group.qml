// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Group.qml of the style nothing. Rows that belong together, under a heading or none.
// With an icon it is a card that opens, in a style whose kit says `foldingGroups`.
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.modules.nexus

ColumnLayout {
    id: root

    property string title
    property string icon
    property string about
    property string value
    property bool open
    property bool first
    default property alias rows: body.data
    readonly property bool folds: root.icon !== "" && Boolean(SettingsKit.kit?.foldingGroups)

    Layout.fillWidth: true
    Layout.topMargin: root.title === "" && !root.first ? Tokens.spacing.largeIncreased : 0
    spacing: root.folds ? 0 : Tokens.spacing.extraSmall / 2
    z: body.rows.some(r => r.z > 0) ? 10 : 0

    SectionHeader {
        visible: root.title !== "" && !root.folds
        first: root.first
        text: root.title
    }

    Loader {
        Layout.fillWidth: true
        active: root.folds
        visible: active
        sourceComponent: RowButton {
            first: true
            last: !root.open
            openBelow: root.open
            icon: root.icon
            text: root.title
            subtext: [root.value, root.about].filter(Boolean).join("  ·  ")
            trailingIcon: root.open ? "expand_less" : "expand_more"
            onClicked: root.open = !root.open
        }
    }

    Item {
        visible: !root.folds || root.open
        Layout.fillWidth: true
        implicitHeight: body.implicitHeight

        Rectangle {
            anchors.fill: parent
            visible: root.folds
            color: SettingsKit.colorValue("cardColor", "transparent")
            bottomLeftRadius: SettingsKit.numberValue("cardRadius", 4)
            bottomRightRadius: bottomLeftRadius
        }

        GroupRows {
            id: body

            joined: root.folds
            width: parent.width
        }
    }
}
