// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.modules.nexus
import qs.modules.nexus.common

// Live preview + accent swatch bar for the style customizer.
// Adapts automatically to the active SettingsKit or Caelestia defaults without knowing any style name.
ConnectedRect {
    id: root

    property string baseName: ""
    property string draftName: ""
    property string draftMode: "dark"
    property color previewBg: "#181926"
    property color previewSurface: "#24273a"
    property color previewFg: "#cad3f5"
    property color previewMuted: "#6e738d"
    property color previewAccent: "#8aadf4"
    property color previewBorder: "#363a4f"
    property var changedParts: []

    signal accentPicked(hex: string)

    readonly property var accentPresets: [
        "#0078d4",
        "#d71921",
        "#8aadf4",
        "#008575",
        "#b146c2",
        "#ca5010",
        "#2e7d32",
        "#e0a800"
    ]

    readonly property color fgColor: SettingsKit.active
        ? SettingsKit.colorValue("fg", Colours.palette.onSurface)
        : Colours.palette.onSurface
    readonly property color subfgColor: SettingsKit.active
        ? SettingsKit.colorValue("subfg", Colours.palette.onSurfaceVariant)
        : Colours.palette.onSurfaceVariant
    readonly property color borderColor: SettingsKit.active
        ? SettingsKit.colorValue("cardBorderColor", Colours.palette.outlineVariant)
        : Colours.palette.outlineVariant
    readonly property string uiFont: (SettingsKit.active && SettingsKit.kit && SettingsKit.kit.fontFamily)
        ? String(SettingsKit.kit.fontFamily)
        : String(Tokens.font.body.small.family)
    readonly property real itemRadius: SettingsKit.active
        ? SettingsKit.numberValue("cardRadius", 4)
        : Tokens.rounding.small

    useKitChrome: true
    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + 28

    ColumnLayout {
        id: body

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 16
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 16

            // Live miniature desktop preview of the draft mix
            Rectangle {
                implicitWidth: 164
                implicitHeight: 98
                radius: Math.max(4, Math.min(10, root.itemRadius + 2))
                color: root.previewBg
                border.width: 1
                border.color: root.previewBorder
                clip: true

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.leftMargin: 12
                    anchors.topMargin: 12
                    width: 98
                    height: 58
                    radius: 4
                    color: root.previewSurface
                    border.width: 1
                    border.color: root.previewBorder

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.margins: 8
                        width: 44
                        height: 5
                        radius: 2
                        color: root.previewFg
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.leftMargin: 8
                        anchors.topMargin: 19
                        width: 70
                        height: 4
                        radius: 2
                        color: root.previewMuted
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.leftMargin: 8
                        anchors.topMargin: 28
                        width: 52
                        height: 4
                        radius: 2
                        color: root.previewMuted
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 8
                        width: 28
                        height: 10
                        radius: 3
                        color: root.previewAccent
                    }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.rightMargin: 10
                    anchors.topMargin: 14
                    width: 34
                    height: 26
                    radius: 4
                    color: root.previewSurface
                    border.width: 1
                    border.color: root.previewBorder

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.margins: 5
                        width: 10
                        height: 10
                        radius: 5
                        color: root.previewAccent
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 5
                        height: 3
                        radius: 1.5
                        color: root.previewMuted
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 16
                    color: root.previewSurface

                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 1
                        color: root.previewBorder
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            width: 10
                            height: 7
                            radius: 2
                            color: root.previewAccent
                        }

                        Rectangle {
                            width: 10
                            height: 7
                            radius: 2
                            color: root.previewMuted
                        }

                        Rectangle {
                            width: 10
                            height: 7
                            radius: 2
                            color: root.previewMuted
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    text: root.draftName.trim() !== ""
                        ? root.draftName.trim()
                        : Tr.tr("Untitled custom style")
                    textFormat: Text.PlainText
                    color: root.fgColor
                    font.family: root.uiFont
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: Tr.tr("Extends %1 · %2")
                        .arg(root.baseName || "default")
                        .arg(root.draftMode === "light" ? Tr.tr("Light") : Tr.tr("Dark"))
                    textFormat: Text.PlainText
                    color: root.subfgColor
                    font.family: root.uiFont
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: root.changedParts.length > 0
                        ? Tr.tr("Mixed parts: %1").arg(root.changedParts.join(", "))
                        : Tr.tr("All parts inherited from %1").arg(root.baseName || "default")
                    textFormat: Text.PlainText
                    color: root.subfgColor
                    font.family: root.uiFont
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }

                RowLayout {
                    Layout.topMargin: 4
                    spacing: 8

                    Text {
                        text: Tr.tr("Accent:")
                        textFormat: Text.PlainText
                        color: root.subfgColor
                        font.family: root.uiFont
                        font.pixelSize: 12
                    }

                    Row {
                        spacing: 6

                        Repeater {
                            model: root.accentPresets

                            delegate: Rectangle {
                                id: swatch

                                required property string modelData
                                readonly property bool selected: Qt.colorEqual(root.previewAccent, swatch.modelData)

                                width: 22
                                height: 22
                                radius: 11
                                color: swatch.modelData
                                border.width: swatch.selected ? 2 : 1
                                border.color: swatch.selected ? root.fgColor : root.borderColor

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.accentPicked(swatch.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
