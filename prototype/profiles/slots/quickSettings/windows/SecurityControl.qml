// SPDX-License-Identifier: GPL-3.0-only
// Laid out like VolumeControl.qml (adapted from end-4/dots-hyprland)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

// The modes of the security, and what the chosen one means now
Item {
    id: root

    required property var services
    required property var bus
    property string screenName: ""

    readonly property var security: root.services?.security ?? null

    signal backRequested()

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    Component.onCompleted: root.security?.refresh()

    WPanelPageColumn {
        anchors.fill: parent

        BodyRectangle {
            implicitHeight: 400
            implicitWidth: 358

            ColumnLayout {
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 4
                }
                spacing: 4

                HeaderRow {
                    Layout.fillWidth: true
                    title: root.tr("Windows Security")
                    onBackRequested: root.backRequested()
                }

                Repeater {
                    model: root.security?.modes ?? []

                    delegate: WChoiceButton {
                        id: choice

                        required property var modelData

                        Layout.fillWidth: true
                        enabled: !root.security.busy
                        text: choice.modelData.title
                        checked: choice.modelData.name === root.security.mode
                        onClicked: root.security.setMode(choice.modelData.name)
                    }
                }

                WText {
                    Layout.fillWidth: true
                    Layout.margins: 12
                    wrapMode: Text.Wrap
                    text: root.security?.error || root.security?.sentence || ""
                    color: root.security?.error || root.security?.trouble ? Looks.colors.danger : Looks.colors.subfg
                }
            }
        }

        WPanelSeparator {}

        FooterRectangle {
            WTextButton {
                anchors {
                    verticalCenter: parent.verticalCenter
                    left: parent.left
                }
                text: root.tr("More security settings")
                onClicked: {
                    root.bus?.close("quickSettings", root.screenName);
                    root.services?.session?.openSettings("security");
                }
            }
        }
    }
}
