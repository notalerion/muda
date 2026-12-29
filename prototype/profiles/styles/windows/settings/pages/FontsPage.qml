// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var all: Qt.fontFamilies()
    readonly property var found: {
        const q = search.text.trim().toLowerCase();
        return q === "" ? root.all : root.all.filter(f => f.toLowerCase().includes(q));
    }
    readonly property int columns: root.narrow ? 1 : 3
    property int shown: 30

    onFoundChanged: root.shown = 30

    LinkRow {
        page: root
        visible: Boolean(root.sys?.hasTool("kcm_fontinst"))
        external: true
        icon: "plus"
        title: root.tr("Install and remove fonts")
        onOpened: root.sys.openTool("kcm_fontinst")
    }
    Heading {
        page: root
        topPadding: 0
        text: root.tr("Available fonts")
    }
    Row {
        spacing: 16

        TextBox {
            id: search

            page: root
            hint: root.tr("Type here to search")
        }
        Label {
            page: root
            anchors.verticalCenter: parent.verticalCenter
            text: root.tr("Fonts found: %1").arg(root.found.length)
            soft: true
        }
    }
    Item {
        width: 1
        height: 4
    }
    Grid {
        id: grid

        width: parent.width
        columns: root.columns
        spacing: 8

        Repeater {
            model: root.found.slice(0, root.shown)

            Rectangle {
                id: card

                required property string modelData

                width: (grid.width - grid.spacing * (root.columns - 1)) / root.columns
                height: 128
                radius: root.kit?.cardRadius ?? 4
                color: root.kit?.cardColor ?? "#2b2b2b"
                border.width: 1
                border.color: root.kit?.cardBorderColor ?? "#353535"

                Text {
                    x: 16
                    y: 14
                    width: parent.width - 32
                    height: 72
                    text: root.tr("The quick brown fox jumps over the lazy dog")
                    font.family: card.modelData
                    font.pixelSize: 20
                    color: root.kit?.fg ?? "#ffffff"
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                    maximumLineCount: 2
                }
                Label {
                    page: root
                    x: 16
                    y: 98
                    width: parent.width - 32
                    text: card.modelData
                    soft: true
                    font.pixelSize: 12
                }
            }
        }
    }
    PushButton {
        page: root
        visible: root.found.length > root.shown
        text: root.tr("Show more")
        onClicked: root.shown += 60
    }
}
