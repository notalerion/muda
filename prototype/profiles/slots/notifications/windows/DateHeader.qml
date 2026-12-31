// Adapted from end-4/dots-hyprland (waffle/notificationCenter/DateHeader.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../styles/windows"

FooterRectangle {
    id: root

    required property var services
    property bool collapsed: false
    // "Show time in Notification Center" of Windows, off at first there too
    property bool showClock: false

    signal toggleCollapsed()

    readonly property var uiLocale: Qt.locale(String(root.services?.i18n?.locale || "en_US"))
    readonly property string formattedDate: {
        const dt = root.services?.clock?.date ?? new Date();
        return root.uiLocale.toString(dt, root.uiLocale.name === "en_US" ? "dddd, MMMM d" : "dddd, d MMMM");
    }

    implicitWidth: 0
    implicitHeight: root.showClock ? 86 : 49
    color: ColorUtils.transparentize(Looks.colors.bgPanelBody, root.collapsed ? 0 : 1)

    Behavior on color {
        ColorFade {}
    }

    SystemClock {
        id: ticking

        enabled: root.showClock
        precision: SystemClock.Seconds
    }

    RowLayout {
        anchors {
            fill: parent
            leftMargin: 16
            rightMargin: 16
            topMargin: 12
            bottomMargin: 12
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Row {
                visible: root.showClock
                spacing: 4

                WText {
                    id: bigTime

                    // The clock of the taskbar decides between 12 and 24 hours
                    readonly property bool twelve: /[ap]\.?m/i.test(String(root.services?.clock?.timeText ?? ""))

                    text: Qt.formatTime(ticking.date, bigTime.twelve ? "h:mm:ss ap" : "HH:mm:ss").replace(/ ?[ap]m$/i, "")
                    font.pixelSize: 28
                    font.weight: Looks.font.weight.strong
                }

                WText {
                    anchors.baseline: bigTime.baseline
                    visible: bigTime.twelve
                    text: Qt.formatTime(ticking.date, "AP")
                    font.pixelSize: Looks.font.pixelSize.large
                }
            }

            WText {
                Layout.fillWidth: true
                font.pixelSize: Looks.font.pixelSize.large
                text: root.formattedDate
            }
        }

        WBorderedButton {
            implicitWidth: 24
            implicitHeight: 24
            padding: 0
            onClicked: root.toggleCollapsed()

            contentItem: Item {
                FluentIcon {
                    id: chevronIcon

                    anchors.centerIn: parent
                    genuine: true
                    implicitSize: 10
                    icon: "chevron-down"
                    rotation: root.collapsed ? 180 : 0

                    Behavior on rotation {
                        Move {
                            ms: 170
                            curve: Motion.even
                        }
                    }
                }
            }
        }
    }
}
