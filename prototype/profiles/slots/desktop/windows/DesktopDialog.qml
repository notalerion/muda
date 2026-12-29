// SPDX-License-Identifier: GPL-3.0-or-later
// Small question in the middle of the screen: title, content, buttons at the lower edge.
// Sizes of WinUI's ContentDialog (MIT): 24 px around, 8 px corners, buttons of equal width.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var services
    property string title: ""
    property int dialogWidth: 440
    // { label, primary, enabled, run }
    property var actions: []
    default property alias content: body.data

    signal dismissed()

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-desktop-menu-windows"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    FocusScope {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.dismissed()

        MouseArea {
            anchors.fill: parent
            onClicked: root.dismissed()
        }

        WRectangularShadow {
            target: card
        }

        Rectangle {
            id: card

            anchors.centerIn: parent
            width: Math.min(root.dialogWidth, parent.width - 32)
            height: heading.height + body.height + footer.height + 68
            radius: Looks.radius.large
            color: Looks.dark ? "#2C2C2C" : "#FFFFFF"
            border.width: 1
            border.color: Looks.dark ? "#424242" : "#DCDCDC"

            MouseArea {
                anchors.fill: parent
            }

            Text {
                id: heading

                x: 24
                y: 22
                width: parent.width - 48
                text: root.title
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                font.family: Looks.font.family.ui
                font.pixelSize: 20
                font.weight: Font.DemiBold
                color: Looks.colors.fg
            }

            FocusScope {
                id: body

                x: 24
                y: heading.y + heading.height + 12
                width: parent.width - 48
                height: childrenRect.height
                focus: true
            }

            Rectangle {
                id: footer

                anchors.bottom: parent.bottom
                x: 1
                width: parent.width - 2
                height: 72
                radius: Looks.radius.large
                color: Looks.tinted(Looks.dark ? "#202020" : "#F3F3F3")

                Row {
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 8

                    Repeater {
                        model: root.actions

                        Rectangle {
                            id: button

                            required property var modelData
                            readonly property bool usable: button.modelData.enabled !== false
                            readonly property bool primary: Boolean(button.modelData.primary) && button.usable

                            width: (footer.width - 40 - 8 * (root.actions.length - 1)) / root.actions.length
                            height: 32
                            radius: Looks.radius.medium
                            opacity: button.usable ? 1 : 0.5
                            color: button.primary
                                ? (mouse.pressed ? Looks.colors.accentActive : (mouse.containsMouse ? Looks.colors.accentHover : Looks.colors.accent))
                                : (mouse.pressed ? Looks.colors.bg2Active : (mouse.containsMouse ? Looks.colors.bg2Hover : Looks.colors.bg2Base))
                            border.width: button.primary ? 0 : 1
                            border.color: Looks.colors.bg2Border

                            Text {
                                anchors.centerIn: parent
                                text: button.modelData.label
                                textFormat: Text.PlainText
                                font.family: Looks.font.family.ui
                                font.pixelSize: 14
                                color: button.primary ? Looks.colors.accentFg : Looks.colors.fg
                            }

                            MouseArea {
                                id: mouse

                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: if (button.usable) button.modelData.run()
                            }
                        }
                    }
                }
            }
        }
    }
}
