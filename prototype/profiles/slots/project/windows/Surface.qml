// SPDX-License-Identifier: GPL-3.0-or-later
// Win + P: which screens show something, and the question whether it stays.
// From: slots/layouts/windows/Surface.qml and slots/quickSettings/windows/ProjectControl.qml
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

WKeyPanel {
    id: root

    readonly property var displays: root.services.displays
    readonly property var looks: ({
            first: { text: root.tr("PC screen only"), icon: "laptop" },
            duplicate: { text: root.tr("Duplicate"), icon: "project" },
            extend: { text: root.tr("Extend"), icon: "project" },
            second: { text: root.tr("Second screen only"), icon: "desktop" }
        })

    slot: "project"
    side: "right"

    card: Rectangle {
        implicitWidth: 360
        implicitHeight: rows.implicitHeight + 73
        width: implicitWidth
        height: implicitHeight
        color: Looks.colors.bgPanelBody
        focus: true
        Component.onCompleted: forceActiveFocus()
        Keys.onPressed: event => event.accepted = root.displays.pressed(event)

        ColumnLayout {
            id: rows

            x: 12
            y: 12
            width: parent.width - 24
            spacing: 4

            WText {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                Layout.bottomMargin: 8
                wrapMode: Text.Wrap
                text: root.displays.trying ? root.tr("Keep these display settings?") : root.tr("Project")
                font.pixelSize: Looks.font.pixelSize.large
            }

            WText {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                visible: root.displays.trying || root.displays.outputs.length < 2
                wrapMode: Text.Wrap
                text: root.displays.trying ? root.tr("Reverting to previous display settings in %1 seconds.").arg(root.displays.modeLeft) : root.tr("Only one screen is connected")
                color: Looks.colors.subfg
            }

            Repeater {
                model: root.displays.trying || root.displays.outputs.length < 2 ? [] : root.displays.modes

                WChoiceButton {
                    id: choice

                    required property string modelData
                    required property int index

                    Layout.fillWidth: true
                    implicitHeight: 48
                    focusPolicy: Qt.NoFocus
                    checked: root.displays.choice === choice.index
                    text: root.looks[choice.modelData].text
                    icon.name: root.looks[choice.modelData].icon
                    onClicked: root.displays.tryMode(choice.modelData)
                }
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 48
            color: Looks.colors.bgPanelFooter

            WBorderlessButton {
                x: 8
                visible: !root.displays.trying
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 32
                implicitWidth: more.implicitWidth + 24
                focusPolicy: Qt.NoFocus
                onClicked: {
                    root.dismiss();
                    root.services.session.openSettings("display");
                }

                contentItem: WText {
                    id: more

                    horizontalAlignment: Text.AlignHCenter
                    text: root.tr("More display settings")
                }
            }

            Row {
                anchors.centerIn: parent
                visible: root.displays.trying
                spacing: 8

                Repeater {
                    model: [{ keep: true, text: root.tr("Keep changes") }, { keep: false, text: root.tr("Revert") }]

                    WBorderedButton {
                        id: answer

                        required property var modelData

                        implicitWidth: 160
                        implicitHeight: 32
                        focusPolicy: Qt.NoFocus
                        checked: root.displays.keepLit === answer.modelData.keep
                        text: answer.modelData.text
                        horizontalAlignment: Text.AlignHCenter
                        onClicked: answer.modelData.keep ? root.displays.keepMode() : root.displays.dropMode()
                    }
                }
            }
        }
    }
}
