// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var files: root.w.services.files
    readonly property var list: (root.files?.recent ?? []).slice(0, 30)

    Component.onCompleted: root.files?.loadRecent()

    Connections {
        target: root.w

        function onLiveChanged(): void {
            if (root.w.live)
                root.files?.loadRecent();
        }
    }

    Rows {
        anchors.fill: parent
        spacing: 0
        model: root.list

        delegate: Tile {
            id: line

            required property var modelData

            width: ListView.view.width
            height: 40
            button: true
            plain: true
            onClicked: root.w.openFile(line.modelData.path)

            Glyph {
                x: 6
                anchors.verticalCenter: parent.verticalCenter
                name: /^image/.test(line.modelData.mime) ? "photo" : /^audio/.test(line.modelData.mime) ? "music_note" : /^video/.test(line.modelData.mime) ? "play_arrow" : "sticky_note_2"
                size: 18
                color: root.w.look.accent
            }
            Column {
                x: 34
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 60

                Txt {
                    width: parent.width
                    text: line.modelData.path.split("/").pop()
                }
                Txt {
                    width: parent.width
                    sub: true
                    font.pixelSize: 11
                    text: line.modelData.path.split("/").slice(0, -1).join("/").replace(root.w.engine.home, "~")
                }
            }
            Txt {
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                sub: true
                font.pixelSize: 11
                text: root.w.age(line.modelData.time)
            }
        }
    }

    Empty {
        visible: root.list.length === 0
        icon: "history"
        text: root.w.tr("Nothing opened yet")
    }
}
