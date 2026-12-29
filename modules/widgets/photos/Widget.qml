// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../kit"

Item {
    id: root

    property var w
    property var list: []
    property int at: 0
    property bool asked: false
    readonly property string folder: root.w.settings.folder ?? ""

    function read(): void {
        root.w.ask(["pictures", root.folder, "200"], 300, said => {
            root.asked = true;
            root.list = (said.pictures ?? []).map(p => p.path);
        });
    }

    function turn(by: int): void {
        root.at = (root.at + by + root.list.length) % Math.max(1, root.list.length);
    }

    onFolderChanged: root.read()
    Component.onCompleted: root.read()

    Timer {
        running: root.w.live && root.w.settings.every > 0 && root.list.length > 1
        interval: Math.max(5, root.w.settings.every) * 1000
        repeat: true
        onTriggered: root.turn(1)
    }

    Photo {
        anchors.fill: parent
        visible: root.list.length > 0
        source: root.list[root.at] ?? ""

        MouseArea {
            id: over

            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.w.openFile(root.list[root.at])
        }

        Row {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 6
            spacing: 4
            visible: root.list.length > 1 && (over.containsMouse || back.hovered || on.hovered)

            Btn {
                id: back

                flat: false
                icon: "chevron_left"
                onClicked: root.turn(-1)
            }
            Btn {
                id: on

                flat: false
                icon: "chevron_right"
                onClicked: root.turn(1)
            }
        }
    }

    Empty {
        visible: root.asked && root.list.length === 0
        icon: "photo"
        text: root.w.tr("No pictures in this folder")
    }
}
