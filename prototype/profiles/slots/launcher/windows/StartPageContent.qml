// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/startMenu/startPage/StartPageContent.qml & StartPageApps.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../../styles/windows"

WPanelPageColumn {
    id: root

    required property var services
    required property var bus
    required property string screenName
    required property StartPins pins

    // "home" or "recent" (more files)
    property string page: "home"

    function resetForClose(): void {
        root.page = "home";
        scrollArea.contentY = 0;
        categoriesSection.closeFolder();
        (userMenuLoader.item as WMenu)?.close();
        (powerMenuLoader.item as WMenu)?.close();
    }

    function reset(): void {
        root.resetForClose();
        root.services.files?.loadRecent?.();
    }

    onPageChanged: {
        scrollArea.contentY = 0;
    }
    Component.onCompleted: root.services.files?.loadRecent?.()

    readonly property var allEntries: root.pins.allEntries

    readonly property int gridColumns: Math.max(3, Math.min(6, Math.round((root.width - 64) / 96)))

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

                // Pinned section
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
                                services: root.services
                                bus: root.bus
                                screenName: root.screenName
                                pins: root.pins
                            }
                        }
                    }
                }

                StartRecommended {
                    Layout.fillWidth: true
                    services: root.services
                    bus: root.bus
                    screenName: root.screenName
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
                    services: root.services
                    bus: root.bus
                    screenName: root.screenName
                    entries: root.allEntries
                    pins: root.pins
                    popupParent: root
                }
            }
        }
    }

    WPanelSeparator {}

    FooterRectangle {
        Layout.fillWidth: true
        implicitHeight: 64

        // User account button (brand-free local account menu)
        WBorderlessButton {
            id: userButton

            anchors {
                left: parent.left
                leftMargin: 59
                verticalCenter: parent.verticalCenter
            }
            implicitWidth: userRow.implicitWidth + 20
            implicitHeight: 40
            onClicked: userMenuLoader.active = true

            contentItem: RowLayout {
                id: userRow

                anchors.centerIn: parent
                spacing: 12

                Rectangle {
                    implicitWidth: 32
                    implicitHeight: 32
                    radius: 16
                    // The grey person of an account without a picture, as in the settings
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

            Loader {
                id: userMenuLoader

                active: false

                sourceComponent: WMenu {
                    y: -implicitHeight - 4
                    hasIcons: true
                    Component.onCompleted: open()
                    onClosed: userMenuLoader.active = false

                    WMenuItem {
                        icon.name: "settings"
                        text: root.services.i18n.tr("Settings")
                        onTriggered: {
                            root.bus.close("launcher", root.screenName);
                            root.services.session.execApp("settings");
                        }
                    }

                    WMenuItem {
                        icon.name: "lock-closed"
                        text: root.services.i18n.tr("Lock")
                        onTriggered: {
                            root.bus.close("launcher", root.screenName);
                            root.services.session.lock();
                        }
                    }

                    WMenuItem {
                        icon.name: "arrow-exit"
                        text: root.services.i18n.tr("Sign out")
                        onTriggered: {
                            root.bus.close("launcher", root.screenName);
                            root.services.session.logout();
                        }
                    }
                }
            }
        }

        // Power menu button
        WBorderlessButton {
            id: powerButton

            anchors {
                right: parent.right
                rightMargin: 50
                verticalCenter: parent.verticalCenter
            }
            implicitWidth: 40
            implicitHeight: 40
            onClicked: powerMenuLoader.active = true

            contentItem: Item {
                FluentIcon {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 1
                    icon: "power"
                    implicitSize: 18
                }
            }

            WToolTip {
                extraVisibleCondition: powerButton.hovered && !powerMenuLoader.active
                text: root.services.i18n.tr("Power")
            }

            Loader {
                id: powerMenuLoader

                active: false

                sourceComponent: WMenu {
                    x: -implicitWidth + powerButton.implicitWidth
                    y: -implicitHeight - 4
                    hasIcons: true
                    Component.onCompleted: open()
                    onClosed: powerMenuLoader.active = false

                    WMenuItem {
                        icon.name: "lock-closed"
                        text: root.services.i18n.tr("Lock")
                        onTriggered: {
                            root.bus.close("launcher", root.screenName);
                            root.services.session.lock();
                        }
                    }

                    WMenuItem {
                        visible: root.services?.session?.canSuspend !== false
                        height: visible ? implicitHeight : 0
                        icon.name: "weather-moon"
                        text: root.services.i18n.tr("Sleep")
                        onTriggered: {
                            root.bus.close("launcher", root.screenName);
                            root.services.session.suspend();
                        }
                    }

                    WMenuItem {
                        icon.name: "arrow-exit"
                        text: root.services.i18n.tr("Sign out")
                        onTriggered: {
                            root.bus.close("launcher", root.screenName);
                            root.services.session.logout();
                        }
                    }

                    WMenuItem {
                        icon.name: "power"
                        text: root.services.i18n.tr("Shut down")
                        onTriggered: {
                            root.bus.close("launcher", root.screenName);
                            root.services.session.poweroff();
                        }
                    }

                    WMenuItem {
                        icon.name: "arrow-counterclockwise"
                        text: root.services.i18n.tr("Restart")
                        onTriggered: {
                            root.bus.close("launcher", root.screenName);
                            root.services.session.reboot();
                        }
                    }
                }
            }
        }
    }
}
