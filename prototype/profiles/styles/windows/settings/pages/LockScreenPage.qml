// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    Card {
        page: root

        Rectangle {
            id: shot

            anchors.horizontalCenter: parent.horizontalCenter
            width: 300
            height: 169
            radius: 8
            color: "#000000"

            Image {
                anchors.fill: parent
                anchors.margins: 4
                source: root.services?.wallpaper?.currentStill ? "file://" + root.services.wallpaper.currentStill : ""
                sourceSize.width: 600
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 26

                Label {
                    page: root
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.services?.clock?.timeText ?? ""
                    color: "#ffffff"
                    font.pixelSize: 30
                    font.weight: Font.DemiBold
                }
                Label {
                    page: root
                    anchors.horizontalCenter: parent.horizontalCenter
                    readonly property var words: Qt.locale(root.services?.i18n?.locale ?? "en_US")

                    text: words.toString(root.services?.clock?.date ?? new Date(), words.name === "en_US" ? "dddd, MMMM d" : "dddd, d MMMM")
                    color: "#ffffff"
                    font.pixelSize: 10
                }
            }
        }
    }
    LinkRow {
        page: root
        icon: "wallpaper"
        title: root.tr("Background")
        sub: root.tr("The lock screen shows the picture of the desktop")
        onOpened: root.go(1050, -1)
    }
    LockRows { page: root }
}
