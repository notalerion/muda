// SPDX-License-Identifier: GPL-3.0-or-later
// Small question in the middle of the screen: title, content, buttons at the lower edge.
// Sizes of WinUI's ContentDialog (MIT): 24 px around, 8 px corners, buttons of equal width.
pragma ComponentBehavior: Bound

import QtQuick

OverDesktop {
    id: root

    required property var services
    required property DesktopSkin skin
    property string title: ""
    property int dialogWidth: 440
    property bool closesBeside: true
    // { label, primary, enabled, run }
    property var actions: []
    default property alias content: body.data

    signal dismissed()

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    FocusScope {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.dismissed()

        MouseArea {
            anchors.fill: parent
            onClicked: if (root.closesBeside) root.dismissed()
        }

        Shade {
            skin: root.skin
            target: card
        }

        Rectangle {
            id: card

            anchors.centerIn: parent
            width: Math.min(root.dialogWidth, parent.width - 32)
            height: heading.height + body.height + footer.height + 68
            radius: root.skin.radius
            color: root.skin.card
            border.width: 1
            border.color: root.skin.cardBorder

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
                font.family: root.skin.font
                font.pixelSize: 20
                font.weight: Font.DemiBold
                color: root.skin.fg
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
                radius: root.skin.radius
                color: root.skin.foot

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
                            radius: root.skin.plateRadius
                            opacity: button.usable ? 1 : 0.5
                            color: button.primary
                                ? (mouse.pressed ? root.skin.accentPressed : (mouse.containsMouse ? root.skin.accentHover : root.skin.accent))
                                : (mouse.pressed ? root.skin.buttonPressed : (mouse.containsMouse ? root.skin.buttonHover : root.skin.button))
                            border.width: button.activeFocus ? 2 : button.primary ? 0 : 1
                            border.color: button.activeFocus ? root.skin.fg : root.skin.buttonBorder
                            activeFocusOnTab: button.usable
                            Keys.onReturnPressed: event => button.press(event)
                            Keys.onEnterPressed: event => button.press(event)
                            Keys.onSpacePressed: event => button.press(event)
                            Keys.onLeftPressed: button.nextItemInFocusChain(false).forceActiveFocus(Qt.BacktabFocusReason)
                            Keys.onRightPressed: button.nextItemInFocusChain(true).forceActiveFocus(Qt.TabFocusReason)

                            function press(event: var): void {
                                if (button.usable && !event.isAutoRepeat)
                                    button.modelData.run();
                            }

                            Text {
                                anchors.centerIn: parent
                                text: button.modelData.label
                                textFormat: Text.PlainText
                                font.family: root.skin.font
                                font.pixelSize: 14
                                color: button.primary ? root.skin.accentInk : root.skin.fg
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
