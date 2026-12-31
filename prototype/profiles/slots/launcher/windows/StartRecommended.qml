// SPDX-License-Identifier: GPL-3.0-or-later
// Files opened last. Sizes from upstream/win-ref/start-3.jpg: rows of 56, icons of 32, columns 288 apart.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

ColumnLayout {
    id: root

    required property var services
    required property var bus
    required property string screenName
    property bool everything: false

    readonly property var files: root.services.files?.recent ?? []

    signal moreClicked()
    signal backClicked()

    function iconOf(file: var): string {
        const mime = String(file?.mime ?? "");
        return root.services.apps.iconForAny([mime.replace("/", "-"), `${mime.split("/")[0]}-x-generic`, "text-x-generic"]);
    }

    // As Windows writes it: "5m ago", "1h ago", "Yesterday at 15:10", then the date
    function whenOf(file: var): string {
        const time = new Date(Number(file?.time ?? 0));
        const now = root.services.clock.date;
        const minutes = Math.max(0, Math.floor((now.getTime() - time.getTime()) / 60000));
        if (minutes < 1)
            return root.services.i18n.tr("Just now");
        if (minutes < 60)
            return root.services.i18n.tr("%1m ago").arg(minutes);
        const yesterday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
        if (time.getTime() >= yesterday.getTime() + 86400000 || minutes < 720)
            return root.services.i18n.tr("%1h ago").arg(Math.floor(minutes / 60));
        if (time.getTime() >= yesterday.getTime())
            return root.services.i18n.tr("Yesterday at %1").arg(root.services.taskbar?.timeText(time, false) ?? Qt.formatTime(time, "HH:mm"));
        return time.toLocaleDateString(Qt.locale(), Locale.ShortFormat);
    }

    spacing: 13

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 32
        Layout.rightMargin: 32

        WText {
            Layout.fillWidth: true
            text: root.services.i18n.tr("Recommended")
            font.pixelSize: Looks.font.pixelSize.large
            font.weight: Looks.font.weight.strong
        }

        WBorderedButton {
            visible: root.everything || root.files.length > 6
            implicitHeight: 24
            implicitWidth: moreRow.implicitWidth + 18
            onClicked: root.everything ? root.backClicked() : root.moreClicked()

            contentItem: Row {
                id: moreRow

                anchors.centerIn: parent
                spacing: 9
                layoutDirection: root.everything ? Qt.RightToLeft : Qt.LeftToRight

                WText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.everything ? root.services.i18n.tr("Back") : root.services.i18n.tr("More")
                }

                FluentIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: root.everything ? "chevron-left" : "chevron-right"
                    implicitSize: 12
                }
            }
        }
    }

    WText {
        visible: root.files.length === 0
        Layout.fillWidth: true
        Layout.leftMargin: 32
        Layout.rightMargin: 32
        text: root.services.i18n.tr("The more you use your device, the more we'll show your recent files here.")
        color: Looks.colors.subfg
        wrapMode: Text.Wrap
    }

    GridLayout {
        visible: root.files.length > 0
        Layout.leftMargin: 22
        columns: 2
        columnSpacing: 24
        rowSpacing: 0

        Repeater {
            model: root.everything ? root.files : root.files.slice(0, 6)

            WButton {
                id: fileButton

                required property var modelData
                readonly property bool menuOpen: Boolean((fileMenuLoader.item as WMenu)?.visible)

                implicitWidth: 264
                implicitHeight: 56
                horizontalPadding: 10
                onClicked: {
                    root.services.search.open(fileButton.modelData);
                    root.bus.close("launcher", root.screenName);
                }
                altAction: () => {
                    fileMenuLoader.active = true;
                    (fileMenuLoader.item as WMenu)?.popup();
                }

                contentItem: RowLayout {
                    spacing: 12

                    WAppIcon {
                        iconName: root.iconOf(fileButton.modelData)
                        implicitSize: 32
                        tryCustomIcon: false
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        WText {
                            Layout.fillWidth: true
                            text: String(fileButton.modelData.name)
                            elide: Text.ElideRight
                        }

                        WText {
                            Layout.fillWidth: true
                            text: root.whenOf(fileButton.modelData)
                            color: Looks.colors.subfg
                            elide: Text.ElideRight
                        }
                    }
                }

                Loader {
                    active: fileButton.shouldShowTooltip && !fileButton.menuOpen

                    sourceComponent: WToolTip {
                        text: String(fileButton.modelData.path)
                        extraVisibleCondition: fileButton.shouldShowTooltip && !fileButton.menuOpen
                    }
                }

                Loader {
                    id: fileMenuLoader

                    active: false

                    sourceComponent: WMenu {
                        downDirection: true
                        hasIcons: true

                        WMenuItem {
                            icon.name: "open"
                            text: root.services.i18n.tr("Open")
                            onTriggered: fileButton.click()
                        }

                        WMenuItem {
                            icon.name: "folder"
                            text: root.services.i18n.tr("Open file location")
                            onTriggered: {
                                root.services.search.show(fileButton.modelData);
                                root.bus.close("launcher", root.screenName);
                            }
                        }
                    }
                }
            }
        }
    }
}
