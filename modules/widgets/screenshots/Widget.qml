// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    property var list: []
    property bool asked: false
    readonly property int rows: root.w.small ? 1 : root.w.large ? 4 : 2

    readonly property string folder: root.w.services.capture?.shotsFolder ?? ""

    onFolderChanged: {
        if (root.asked)
            root.read();
    }

    function read(): void {
        if (root.folder === "")
            return;
        root.w.ask(["pictures", root.folder, "8"], 5, said => {
            root.asked = true;
            root.list = said.pictures ?? [];
        });
    }

    Component.onCompleted: root.read()

    Connections {
        target: root.w

        function onLiveChanged(): void {
            if (root.w.live)
                root.read();
        }
    }

    Btn {
        x: parent.width - 54
        y: -32
        visible: !root.w.trial && Boolean(root.w.services.capture)
        icon: "add"
        hint: root.w.tr("New screenshot")
        onClicked: root.w.services.capture.screenshot("region")
    }

    Grid {
        columns: 2
        spacing: 8

        Repeater {
            model: root.list.slice(0, root.rows * 2)

            delegate: Photo {
                id: one

                required property var modelData

                width: (root.width - 8) / 2
                height: (root.height - (root.rows - 1) * 8) / root.rows
                source: one.modelData.path

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 18
                    color: "#99000000"

                    Txt {
                        x: 6
                        height: parent.height
                        color: "#ffffff"
                        font.pixelSize: 10
                        text: root.w.age(one.modelData.time)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.w.openFile(one.modelData.path)
                }
            }
        }
    }

    Empty {
        visible: root.asked && root.list.length === 0
        icon: "photo"
        text: root.w.tr("No screenshots yet")
    }
}
