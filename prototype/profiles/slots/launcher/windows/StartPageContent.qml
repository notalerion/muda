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

    // "home", "all" (every app by letter) or "recent" (more files)
    property string page: "home"
    readonly property bool showAllApps: root.page === "all"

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

    // Flat virtualized rows (letter header + app rows), built only when viewing All apps
    readonly property var allAppsRows: {
        if (!root.showAllApps)
            return [];
        const rows = [];
        let lastLetter = "";
        for (const entry of root.allEntries) {
            const label = String(entry?.displayName ?? Looks.appName(String(entry?.id ?? ""), String(entry?.name ?? "")));
            const first = label.trim().charAt(0).normalize("NFD").charAt(0).toUpperCase();
            const letter = first.toLowerCase() !== first ? first : "#";
            if (letter !== lastLetter) {
                lastLetter = letter;
                rows.push({
                    isHeader: true,
                    letter: letter,
                    appId: "",
                    appName: "",
                    iconSource: ""
                });
            }
            const id = String(entry?.id ?? "");
            rows.push({
                isHeader: false,
                letter: "",
                appId: id,
                appName: label,
                iconSource: String(entry?.iconSource ?? (root.services.apps.iconFor(id) || id))
            });
        }
        return rows;
    }

    readonly property int gridColumns: Math.max(3, Math.min(6, Math.round((root.width - 64) / 96)))

    BodyRectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true

        StyledFlickable {
            id: scrollArea

            visible: !root.showAllApps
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

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 32
                        Layout.rightMargin: 32

                        WText {
                            Layout.fillWidth: true
                            text: root.services.i18n.tr("Pinned")
                            font.pixelSize: Looks.font.pixelSize.large
                            font.weight: Looks.font.weight.strong
                        }

                        WBorderedButton {
                            implicitHeight: 24
                            implicitWidth: allBtnRow.implicitWidth + 12
                            onClicked: root.page = "all"

                            contentItem: Row {
                                id: allBtnRow

                                anchors {
                                    left: parent.left
                                    leftMargin: 8
                                    verticalCenter: parent.verticalCenter
                                }
                                spacing: 9

                                WText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.services.i18n.tr("All apps")
                                }

                                FluentIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: "chevron-right"
                                    implicitSize: 12
                                }
                            }
                        }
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
                    visible: root.page !== "all"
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
                    Layout.leftMargin: 32
                    Layout.bottomMargin: 14
                    services: root.services
                    bus: root.bus
                    screenName: root.screenName
                    entries: root.allEntries
                    pins: root.pins
                    popupParent: root
                }
            }
        }

        Loader {
            anchors {
                fill: parent
                leftMargin: 31
                rightMargin: 33
                topMargin: 28
                bottomMargin: 14
            }
            active: root.showAllApps
            visible: root.showAllApps

            sourceComponent: ColumnLayout {
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 32
                    Layout.rightMargin: 32

                    WText {
                        Layout.fillWidth: true
                        text: root.services.i18n.tr("All apps")
                        font.pixelSize: Looks.font.pixelSize.large
                        font.weight: Looks.font.weight.strong
                    }

                    WBorderedButton {
                        implicitHeight: 24
                        implicitWidth: backBtnRow.implicitWidth + 18
                        onClicked: root.page = "home"

                        contentItem: Row {
                            id: backBtnRow

                            anchors.centerIn: parent
                            spacing: 4

                            FluentIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                icon: "chevron-left"
                                implicitSize: 12
                            }

                            WText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.services.i18n.tr("Back")
                            }
                        }
                    }
                }

                WListView {
                    id: allAppsList

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.leftMargin: 22
                    Layout.rightMargin: 22
                    clip: true
                    spacing: 0
                    reuseItems: true
                    displaced: null
                    model: root.allAppsRows

                    delegate: Item {
                        id: allRowItem

                        required property var modelData

                        readonly property bool isHeader: Boolean(allRowItem.modelData?.isHeader)
                        readonly property string appId: String(allRowItem.modelData?.appId ?? "")
                        readonly property string appName: String(allRowItem.modelData?.appName ?? "")
                        readonly property string iconSource: String(allRowItem.modelData?.iconSource ?? "")

                        width: allAppsList.width
                        height: 40

                        WText {
                            visible: allRowItem.isHeader
                            width: 44
                            height: 40
                            text: String(allRowItem.modelData?.letter ?? "")
                            font.pixelSize: Looks.font.pixelSize.large
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }

                        WButton {
                            visible: !allRowItem.isHeader
                            width: parent.width
                            height: 40
                            implicitHeight: 40
                            horizontalPadding: 10
                            onClicked: {
                                root.services.apps.launch(allRowItem.appId);
                                root.bus.close("launcher", root.screenName);
                            }

                            contentItem: RowLayout {
                                spacing: 20

                                Item {
                                    implicitWidth: 24
                                    implicitHeight: 24

                                    WAppIcon {
                                        id: rowIcon

                                        anchors.centerIn: parent
                                        iconName: allRowItem.isHeader ? "" : allRowItem.iconSource
                                        implicitSize: 24
                                        tryCustomIcon: false
                                    }

                                    Loader {
                                        anchors.fill: parent
                                        active: !allRowItem.isHeader && rowIcon.source.toString() === ""

                                        sourceComponent: FluentIcon {
                                            anchors.centerIn: parent
                                            icon: WIcons.guessIconForName(allRowItem.appName)
                                            implicitSize: 18
                                            color: Looks.colors.accent
                                        }
                                    }
                                }

                                WText {
                                    Layout.fillWidth: true
                                    text: allRowItem.appName
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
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
