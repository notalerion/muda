// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// "Select a default app for .txt files"
Dialog {
    id: root

    property var type: null
    property string chosen: ""

    function ask(type: var): void {
        root.type = type;
        root.chosen = type.app;
        root.open();
    }

    title: root.type ? (root.type.link ? root.page.tr("Select a default app for %1 links") : root.page.tr("Select a default app for %1 files")).arg(root.type.ends[0]) : ""
    accept: root.page?.tr("Set default") ?? ""
    ready: root.chosen !== "" && root.chosen !== root.type?.app
    onAccepted: root.page.sys.setDefaultApp(root.chosen, [root.type.type])

    Flickable {
        width: parent.width
        height: Math.min(contentHeight, 320)
        contentHeight: list.height
        clip: true

        Column {
            id: list

            width: parent.width

            Repeater {
                model: root.type?.apps ?? []

                Rectangle {
                    id: row

                    required property string modelData
                    readonly property var app: root.page.sys.app(row.modelData)
                    readonly property bool selected: row.modelData === root.chosen

                    visible: row.app !== null
                    width: list.width
                    height: 48
                    radius: 4
                    color: row.selected || over.containsMouse ? (root.page?.kit?.navHover ?? "#0fffffff") : "transparent"

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.selected
                        width: 3
                        height: 16
                        radius: 2
                        color: root.page?.kit?.accent ?? "#4cc2ff"
                    }
                    Image {
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        width: 24
                        height: 24
                        sourceSize.width: 48
                        sourceSize.height: 48
                        source: row.app?.picture ?? ""
                    }
                    Label {
                        x: 52
                        anchors.verticalCenter: parent.verticalCenter
                        width: now.x - x - 8
                        page: root.page
                        text: row.app?.name ?? ""
                        textFormat: Text.PlainText
                    }
                    Label {
                        id: now

                        x: parent.width - width - 12
                        anchors.verticalCenter: parent.verticalCenter
                        page: root.page
                        soft: true
                        font.pixelSize: 12
                        text: row.modelData === root.type?.app ? root.page.tr("Default") : ""
                    }
                    MouseArea {
                        id: over

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.chosen = row.modelData
                    }
                }
            }
        }
    }
}
