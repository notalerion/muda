// SPDX-License-Identifier: GPL-3.0-or-later
// Win + P: which screens show something, and the question whether it stays. The default style uses it too.
// From: slots/layouts/nothing/Surface.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing"

KeyPanel {
    id: root

    readonly property var displays: root.services.displays
    readonly property var looks: ({
            first: { text: root.tr("This screen only"), icon: "laptop", symbol: "laptop_windows" },
            duplicate: { text: root.tr("Duplicate"), icon: "folder_copy", symbol: "content_copy" },
            extend: { text: root.tr("Extend"), icon: "expand_content", symbol: "devices" },
            second: { text: root.tr("Second screen only"), icon: "monitor", symbol: "desktop_windows" }
        })

    slot: "project"

    component Choice: Rectangle {
        id: button

        property string label: ""
        property bool lit: false

        signal pressed

        width: Math.max(132, words.implicitWidth + 32)
        height: 44
        radius: 18
        color: button.lit ? (root.tokens?.plain ? root.theme.accent : root.theme.fg) : area.containsMouse ? root.theme.s3 : root.theme.s2

        KeyText {
            id: words

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: button.height > 60 ? 16 : (button.height - height) / 2
            tokens: root.tokens
            text: button.label
            color: button.lit ? root.theme.bg : root.theme.fg
            px: 11
        }

        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            onClicked: button.pressed()
        }
    }

    card: Column {
        padding: 20
        spacing: 16
        focus: true
        Keys.onPressed: event => event.accepted = root.displays.pressed(event)

        KeyText {
            anchors.horizontalCenter: parent.horizontalCenter
            tokens: root.tokens
            text: root.displays.trying ? root.tr("Keep these display settings?") : root.displays.outputs.length > 1 ? root.tr("Choose the screens") : root.tr("Only one screen is connected")
            color: root.theme.fg
            px: 14
        }

        KeyText {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.displays.trying
            tokens: root.tokens
            text: root.tr("Back to before in %1 seconds").arg(root.displays.modeLeft)
            color: root.theme.grey
            px: 11
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !root.displays.trying && root.displays.outputs.length > 1
            spacing: 8

            Repeater {
                model: root.displays.modes

                Choice {
                    id: choice

                    required property string modelData
                    required property int index

                    height: 96
                    lit: root.displays.choice === choice.index
                    label: root.looks[choice.modelData].text
                    onPressed: root.displays.tryMode(choice.modelData)

                    KeyIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 18
                        tokens: root.tokens
                        theme: root.theme
                        name: root.looks[choice.modelData].icon
                        symbol: root.looks[choice.modelData].symbol
                        size: 28
                        lit: choice.lit
                        button: false
                    }
                }
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.displays.trying
            spacing: 8

            Choice {
                label: root.tr("Go back")
                lit: !root.displays.keepLit
                onPressed: root.displays.dropMode()
            }

            Choice {
                label: root.tr("Keep")
                lit: root.displays.keepLit
                onPressed: root.displays.keepMode()
            }
        }
    }
}
