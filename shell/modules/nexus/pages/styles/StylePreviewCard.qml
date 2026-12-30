// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.modules.nexus
import qs.modules.nexus.common

// Style-agnostic style preview card.
// Uses ConnectedRect with useKitChrome: true and SettingsKit colour/metric tokens
// (falling back to Caelestia Colours/Tokens when no kit is active), so it looks
// native in default, windows, and nothing without knowing any style name.
ConnectedRect {
    id: root

    required property var profileData
    property bool isActive: false
    property bool isBase: false

    signal activateRequested(name: string)
    signal mixRequested(name: string)

    readonly property bool isBroken: String(root.profileData?.state ?? "") === "broken"
    readonly property bool isUser: String(root.profileData?.source ?? "") === "user"
    readonly property string profileName: String(root.profileData?.name ?? "")
    readonly property string profileLabel: root.isUser ? String(root.profileData?.label ?? root.profileName) : root.title(root.profileName)
    readonly property string extendsName: String(root.profileData?.extends ?? "")
    // Our styles are called Default, Nothing and Windows
    function title(name: string): string {
        return ["default", "nothing", "windows"].includes(name) ? name.charAt(0).toUpperCase() + name.slice(1) : name;
    }

    readonly property string profileMode: String(root.profileData?.mode ?? "dark")
    readonly property string errorReason: String(root.profileData?.error ?? "")
    readonly property var profileTokens: root.profileData?.tokens ?? ({})
    readonly property int slotCount: Object.keys(root.profileData?.slots ?? ({})).length

    // Active kit colours (or Caelestia defaults when no kit is active)
    readonly property color fgColor: SettingsKit.active
        ? SettingsKit.colorValue("fg", Colours.palette.onSurface)
        : Colours.palette.onSurface
    readonly property color subfgColor: SettingsKit.active
        ? SettingsKit.colorValue("subfg", Colours.palette.onSurfaceVariant)
        : Colours.palette.onSurfaceVariant
    readonly property color accentColor: SettingsKit.active
        ? SettingsKit.colorValue("accent", Colours.palette.primary)
        : Colours.palette.primary
    readonly property color accentFgColor: SettingsKit.active
        ? SettingsKit.colorValue("accentFg", Colours.palette.onPrimary)
        : Colours.palette.onPrimary
    readonly property color markColor: SettingsKit.colorValue("markColor", root.accentColor)
    readonly property color markInk: SettingsKit.colorValue("markInk", root.accentFgColor)
    readonly property real pointWidth: SettingsKit.numberValue("pointWidth", 3)
    readonly property real pointHeight: SettingsKit.numberValue("pointHeight", 36)
    readonly property color borderColor: SettingsKit.active
        ? SettingsKit.colorValue("cardBorderColor", Colours.palette.outlineVariant)
        : Colours.palette.outlineVariant
    readonly property color hoverOverlay: SettingsKit.active
        ? SettingsKit.colorValue("cardHover", Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06))
        : Qt.rgba(Colours.palette.onSurface.r, Colours.palette.onSurface.g, Colours.palette.onSurface.b, 0.05)
    readonly property color errorColor: SettingsKit.active
        ? SettingsKit.colorValue("danger", SettingsKit.colorValue("errorColor", "#d13438"))
        : Colours.palette.error
    readonly property string uiFont: (SettingsKit.active && SettingsKit.kit && SettingsKit.kit.fontFamily)
        ? String(SettingsKit.kit.fontFamily)
        : String(Tokens.font.body.small.family)
    readonly property real itemRadius: SettingsKit.active
        ? SettingsKit.numberValue("cardRadius", 4)
        : Tokens.rounding.small

    // Preview miniature palette derived strictly from this profile's resolved tokens
    readonly property color prevBg: root.profileTokens?.bg ?? (root.profileMode === "light" ? "#f3f3f3" : "#181926")
    readonly property color prevSurface: root.profileTokens?.surface ?? (root.profileMode === "light" ? "#ffffff" : "#24273a")
    readonly property color prevFg: root.profileTokens?.fg ?? (root.profileMode === "light" ? "#1a1a1a" : "#cad3f5")
    readonly property color prevMuted: root.profileTokens?.muted ?? (root.profileMode === "light" ? "#707070" : "#6e738d")
    readonly property color prevAccent: root.profileTokens?.accent ?? "#8aadf4"
    readonly property color prevBorder: root.profileTokens?.border ?? "#363a4f"

    useKitChrome: true
    Layout.fillWidth: true
    implicitHeight: Math.max(84, contentRow.implicitHeight + 24)

    Rectangle {
        anchors.fill: parent
        radius: root.outerRadius
        color: root.hoverOverlay
        visible: !root.isBroken && cardMouse.containsMouse
    }

    Rectangle {
        visible: root.isActive && !root.isBroken
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Math.max(3, Math.round(root.outerRadius * 0.2))
        width: root.pointWidth
        height: Math.min(root.pointHeight, parent.height - 20)
        radius: width / 2
        color: root.accentColor
    }

    MouseArea {
        id: cardMouse

        anchors.fill: parent
        enabled: !root.isBroken
        hoverEnabled: true
        cursorShape: root.isBroken ? Qt.ForbiddenCursor : Qt.PointingHandCursor
        onClicked: root.activateRequested(root.profileName)
    }

    RowLayout {
        id: contentRow

        anchors.fill: parent
        anchors.leftMargin: Math.max(16, root.pointWidth + 20)
        anchors.rightMargin: 16
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 14

        // Miniature desktop preview rendered from the style's own tokens
        Rectangle {
            id: previewFrame

            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 104
            implicitHeight: 62
            radius: Math.max(3, Math.min(8, root.itemRadius))
            color: root.prevBg
            border.width: 1
            border.color: root.isBroken ? root.errorColor : (root.isActive ? root.markColor : root.prevBorder)
            clip: true
            opacity: root.isBroken ? 0.55 : 1.0

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.leftMargin: 10
                anchors.topMargin: 9
                width: 62
                height: 34
                radius: 3
                color: root.prevSurface
                border.width: 1
                border.color: root.prevBorder

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.margins: 5
                    width: 28
                    height: 4
                    radius: 2
                    color: root.prevFg
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.leftMargin: 5
                    anchors.topMargin: 13
                    width: 42
                    height: 3
                    radius: 1.5
                    color: root.prevMuted
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 5
                    width: 16
                    height: 6
                    radius: 2
                    color: root.prevAccent
                }
            }

            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.rightMargin: 9
                anchors.topMargin: 11
                width: 14
                height: 14
                radius: 3
                color: root.prevSurface
                border.width: 1
                border.color: root.prevBorder

                Rectangle {
                    anchors.centerIn: parent
                    width: 6
                    height: 6
                    radius: 3
                    color: root.prevAccent
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 11
                color: root.prevSurface

                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: root.prevBorder
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 4

                    Rectangle {
                        width: 6
                        height: 5
                        radius: 1.5
                        color: root.prevAccent
                    }

                    Rectangle {
                        width: 6
                        height: 5
                        radius: 1.5
                        color: root.prevMuted
                    }

                    Rectangle {
                        width: 6
                        height: 5
                        radius: 1.5
                        color: root.prevMuted
                    }
                }
            }

            Text {
                visible: root.isBroken
                anchors.centerIn: parent
                text: "!"
                textFormat: Text.PlainText
                color: root.errorColor
                font.family: root.uiFont
                font.pixelSize: 22
                font.weight: Font.Bold
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.profileLabel
                    textFormat: Text.PlainText
                    color: root.isBroken ? root.subfgColor : root.fgColor
                    font.family: root.uiFont
                    font.pixelSize: 14
                    font.weight: root.isActive ? Font.DemiBold : Font.Medium
                    elide: Text.ElideRight
                }

                Rectangle {
                    visible: root.isActive && !root.isBroken
                    implicitWidth: activeLbl.implicitWidth + 12
                    implicitHeight: 20
                    radius: Math.min(10, root.itemRadius + 2)
                    color: root.markColor

                    Text {
                        id: activeLbl

                        anchors.centerIn: parent
                        text: Tr.tr("Active")
                        textFormat: Text.PlainText
                        color: root.markInk
                        font.family: root.uiFont
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }

                Rectangle {
                    visible: root.isUser
                    implicitWidth: userLbl.implicitWidth + 12
                    implicitHeight: 20
                    radius: Math.min(10, root.itemRadius + 2)
                    color: "transparent"
                    border.width: 1
                    border.color: root.borderColor

                    Text {
                        id: userLbl

                        anchors.centerIn: parent
                        text: Tr.tr("User")
                        textFormat: Text.PlainText
                        color: root.subfgColor
                        font.family: root.uiFont
                        font.pixelSize: 11
                    }
                }

                Rectangle {
                    visible: root.isBroken
                    implicitWidth: brokenLbl.implicitWidth + 12
                    implicitHeight: 20
                    radius: Math.min(10, root.itemRadius + 2)
                    color: Qt.rgba(root.errorColor.r, root.errorColor.g, root.errorColor.b, 0.16)
                    border.width: 1
                    border.color: root.errorColor

                    Text {
                        id: brokenLbl

                        anchors.centerIn: parent
                        text: Tr.tr("Broken")
                        textFormat: Text.PlainText
                        color: root.errorColor
                        font.family: root.uiFont
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }

                Item {
                    Layout.fillWidth: true
                }
            }

            Text {
                Layout.fillWidth: true
                text: {
                    if (root.isBroken)
                        return root.errorReason !== "" ? root.errorReason : Tr.tr("Invalid style definition");
                    const bits = [];
                    if (root.extendsName !== "")
                        bits.push(Tr.tr("Extends %1").arg(root.title(root.extendsName)));
                    else
                        bits.push(root.isUser ? Tr.tr("Custom style") : Tr.tr("Built-in"));
                    bits.push(root.profileMode === "light" ? Tr.tr("Light") : Tr.tr("Dark"));
                    bits.push(Tr.tr("%1 parts").arg(root.slotCount));
                    return bits.join(" · ");
                }
                textFormat: Text.PlainText
                color: root.isBroken ? root.errorColor : root.subfgColor
                font.family: root.uiFont
                font.pixelSize: 12
                wrapMode: root.isBroken ? Text.WordWrap : Text.NoWrap
                elide: root.isBroken ? Text.ElideNone : Text.ElideRight
            }

            Row {
                visible: !root.isBroken
                spacing: 6

                Repeater {
                    model: [root.prevBg, root.prevSurface, root.prevAccent, root.prevFg]

                    delegate: Rectangle {
                        required property color modelData

                        width: 14
                        height: 14
                        radius: 7
                        color: modelData
                        border.width: 1
                        border.color: root.borderColor
                    }
                }
            }
        }

        Rectangle {
            visible: !root.isBroken
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: mixLbl.implicitWidth + 18
            implicitHeight: 30
            radius: Math.max(4, root.itemRadius)
            color: root.isBase
                ? Qt.alpha(root.markColor, 0.16)
                : (mixMouse.containsMouse ? root.hoverOverlay : "transparent")
            border.width: 1
            border.color: root.isBase ? root.markColor : root.borderColor

            Text {
                id: mixLbl

                anchors.centerIn: parent
                text: root.isBase ? Tr.tr("Editing") : Tr.tr("Mix")
                textFormat: Text.PlainText
                color: root.isBase ? root.markColor : root.fgColor
                font.family: root.uiFont
                font.pixelSize: 12
                font.weight: root.isBase ? Font.DemiBold : Font.Normal
            }

            MouseArea {
                id: mixMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    mouse.accepted = true;
                    root.mixRequested(root.profileName);
                }
            }
        }
    }
}
