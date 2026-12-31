// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/startMenu/startPage/StartPageContent.qml & StartPageApps.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../../styles/windows"

WPanelPageColumn {
    id: root

    required property StartPins pins

    property string page: "home"
    readonly property var services: root.pins.services
    readonly property int gridColumns: Math.max(3, Math.min(6, Math.round((root.width - 64) / 96)))

    signal leave

    function deed(text: string, sign: string, run: var): var {
        return { text: text, sign: sign, leaves: true, run: run };
    }

    function lockDeed(): var {
        return root.deed(root.services.i18n.tr("Lock"), "lock-closed", () => root.services.session.lock());
    }

    function leaveDeed(): var {
        return root.deed(root.services.i18n.tr("Sign out"), "arrow-exit", () => root.services.session.logout());
    }

    function resetForClose(): void {
        root.page = "home";
        scrollArea.contentY = 0;
        categoriesSection.closeFolder();
        userMenu.close();
        powerMenu.close();
    }

    function reset(): void {
        root.resetForClose();
        root.services.files?.loadRecent?.();
    }

    onPageChanged: scrollArea.contentY = 0
    Component.onCompleted: root.services.files?.loadRecent?.()

    BodyRectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true

        StyledFlickable {
            id: scrollArea

            anchors {
                fill: parent
                leftMargin: 31 // the pane adds its border
                rightMargin: 33
                topMargin: 28
                bottomMargin: 14
            }
            contentWidth: scrollArea.width
            contentHeight: sectionsCol.implicitHeight
            clip: true

            ColumnLayout {
                id: sectionsCol

                width: scrollArea.width
                spacing: 30

                ColumnLayout {
                    visible: root.page === "home"
                    Layout.fillWidth: true
                    spacing: 13

                    WText {
                        Layout.fillWidth: true
                        Layout.leftMargin: 32
                        text: root.services.i18n.tr("Pinned")
                        font.pixelSize: Looks.font.pixelSize.large
                        font.weight: Looks.font.weight.strong
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: root.gridColumns
                        columnSpacing: 0
                        rowSpacing: 0
                        uniformCellWidths: true

                        Repeater {
                            model: root.pins.entries

                            StartAppButton {
                                required property var modelData

                                Layout.fillWidth: true
                                appEntry: modelData
                                pins: root.pins
                                onLeave: root.leave()
                            }
                        }
                    }
                }

                StartRecommended {
                    Layout.fillWidth: true
                    services: root.services
                    onLeave: root.leave()
                    everything: root.page === "recent"
                    onMoreClicked: root.page = "recent"
                    onBackClicked: root.page = "home"
                }

                StartCategories {
                    id: categoriesSection

                    visible: root.page === "home"
                    Layout.fillWidth: true
                    Layout.bottomMargin: 14
                    gridColumns: root.gridColumns
                    pins: root.pins
                    onLeave: root.leave()
                    popupParent: root
                }
            }
        }
    }

    WPanelSeparator {}

    FooterRectangle {
        Layout.fillWidth: true
        implicitHeight: 64

        WBorderlessButton {
            id: userButton

            anchors {
                left: parent.left
                leftMargin: 59
                verticalCenter: parent.verticalCenter
            }
            implicitWidth: userRow.implicitWidth + 20
            implicitHeight: 40
            onClicked: userMenu.open()

            contentItem: RowLayout {
                id: userRow

                anchors.centerIn: parent
                spacing: 12

                Rectangle {
                    implicitWidth: 32
                    implicitHeight: 32
                    radius: 16
                    color: face.visible ? "transparent" : (Looks.dark ? "#4A4A4A" : "#D4D4D4")

                    FluentIcon {
                        visible: !face.visible
                        anchors.centerIn: parent
                        icon: "person"
                        filled: true
                        implicitSize: 20
                        color: Looks.dark ? "#B4B4B4" : "#7A7A7A"
                    }

                    WUserAvatar {
                        id: face

                        anchors.fill: parent
                        visible: status === Image.Ready
                        source: String(root.services.system.avatar ?? "")
                    }
                }

                WText {
                    Layout.fillWidth: true
                    text: String(root.services.system.displayName || root.services.system.user || "user")
                }
            }

            WMenuLoader {
                id: userMenu

                up: true
                rows: () => [
                    root.deed(root.services.i18n.tr("Settings"), "settings", () => root.services.session.execApp("settings")),
                    root.lockDeed(),
                    root.leaveDeed()
                ]
                onLeave: root.leave()
            }
        }

        WBorderlessButton {
            id: powerButton

            anchors {
                right: parent.right
                rightMargin: 50
                verticalCenter: parent.verticalCenter
            }
            implicitWidth: 40
            implicitHeight: 40
            onClicked: powerMenu.open()

            contentItem: Item {
                FluentIcon {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 1
                    icon: "power"
                    implicitSize: 18
                }
            }

            WToolTip {
                extraVisibleCondition: powerButton.hovered && !powerMenu.active
                text: root.services.i18n.tr("Power")
            }

            WMenuLoader {
                id: powerMenu

                up: true
                fromRight: true
                rows: () => [
                    root.lockDeed(),
                    ...(root.services.session.canSuspend ? [root.deed(root.services.i18n.tr("Sleep"), "weather-moon", () => root.services.session.suspend())] : []),
                    root.leaveDeed(),
                    root.deed(root.services.i18n.tr("Shut down"), "power", () => root.services.session.poweroff()),
                    root.deed(root.services.i18n.tr("Restart"), "arrow-counterclockwise", () => root.services.session.reboot())
                ]
                onLeave: root.leave()
            }
        }
    }
}
