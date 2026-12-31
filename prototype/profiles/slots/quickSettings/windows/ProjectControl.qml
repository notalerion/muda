// SPDX-License-Identifier: GPL-3.0-only
// Laid out like VolumeControl.qml (adapted from end-4/dots-hyprland)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

// What the second screen shows
Item {
    id: root

    required property var services
    required property var bus
    property string screenName: ""

    readonly property var sys: root.services?.system ?? null

    signal backRequested()

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    WPanelPageColumn {
        anchors.fill: parent

        BodyRectangle {
            implicitHeight: 340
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
                    title: root.tr("Project")
                    onBackRequested: root.backRequested()
                }

                Repeater {
                    model: [
                        { mode: "first", icon: "laptop", text: root.tr("PC screen only") },
                        { mode: "duplicate", icon: "project", text: root.tr("Duplicate") },
                        { mode: "extend", icon: "project", text: root.tr("Extend") },
                        { mode: "second", icon: "desktop", text: root.tr("Second screen only") }
                    ]

                    delegate: WChoiceButton {
                        id: choice

                        required property var modelData

                        Layout.fillWidth: true
                        implicitHeight: 48
                        checked: root.sys?.displayMode === choice.modelData.mode
                        text: choice.modelData.text
                        icon.name: choice.modelData.icon
                        onClicked: root.services.displays.tryMode(choice.modelData.mode)
                    }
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
                text: root.tr("More display settings")
                onClicked: {
                    root.bus?.close("quickSettings", root.screenName);
                    root.services?.session?.openSettings("display");
                }
            }
        }
    }
}
