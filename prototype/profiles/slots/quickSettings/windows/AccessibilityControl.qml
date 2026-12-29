// SPDX-License-Identifier: GPL-3.0-only
// Laid out like VolumeControl.qml (adapted from end-4/dots-hyprland)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

// What the compositor can do for sight; Windows has Narrator, mono audio and sticky keys here too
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
                    title: root.tr("Accessibility")
                    onBackRequested: root.backRequested()
                }

                Repeater {
                    model: [
                        { icon: "zoom-in", text: root.tr("Magnifier"), on: Boolean(root.sys?.magnifier), set: on => root.sys.setMagnifier(on) },
                        { icon: "color", text: root.tr("Color filters"), on: Boolean(root.sys?.colorFilter), set: on => root.sys.setColorFilter(on) }
                    ]

                    delegate: RowLayout {
                        id: row

                        required property var modelData

                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        Layout.leftMargin: 12
                        Layout.rightMargin: 12
                        spacing: 14

                        FluentIcon {
                            genuine: true
                            implicitSize: 16
                            icon: row.modelData.icon
                        }

                        WText {
                            Layout.fillWidth: true
                            text: row.modelData.text
                            font.pixelSize: Looks.font.pixelSize.large
                        }

                        WSwitch {
                            checked: row.modelData.on
                            Accessible.name: row.modelData.text
                            onToggled: row.modelData.set(checked)
                        }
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
                text: root.tr("More accessibility settings")
                onClicked: {
                    root.bus?.close("quickSettings", root.screenName);
                    root.services?.session?.openSettings("accessibility");
                }
            }
        }
    }
}
