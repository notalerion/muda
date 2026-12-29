// SPDX-License-Identifier: GPL-3.0-or-later
// widgets.py reads the feed when the board opens and the last answer is older than 20 minutes. No address: nothing goes out
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property string feed: root.w.settings.feed ?? ""
    property var items: []
    property string trouble: ""
    property string heading: ""
    readonly property bool pictures: root.w.settings.pictures

    function read(): void {
        root.trouble = "";
        if (root.feed === "") {
            root.items = [];
            root.heading = "";
        } else if (root.w.live)
            root.w.ask(["feed", root.feed], 1200, said => {
                root.trouble = said.ok ? "" : said.error;
                root.items = said.items ?? [];
                root.heading = said.title ?? "";
            });
    }

    onFeedChanged: root.read()
    Component.onCompleted: root.read()

    Connections {
        target: root.w

        function onLiveChanged(): void {
            root.read();
        }
    }

    Rows {
        anchors.fill: parent
        visible: root.items.length > 0
        model: root.items

        delegate: Tile {
            id: line

            required property var modelData
            readonly property bool picture: root.pictures && line.modelData.picture !== ""

            width: ListView.view.width
            height: 72
            button: true
            onClicked: root.w.openLink(line.modelData.link)

            Photo {
                x: 6
                y: 6
                width: 80
                height: 60
                visible: line.picture
                source: line.picture ? line.modelData.picture : ""
            }
            Txt {
                x: line.picture ? 96 : 10
                y: 6
                width: parent.width - x - 8
                height: 44
                verticalAlignment: Text.AlignTop
                wrapMode: Text.Wrap
                maximumLineCount: 3
                strong: true
                text: line.modelData.title
            }
            Txt {
                x: line.picture ? 96 : 10
                y: 52
                sub: true
                font.pixelSize: 11
                text: line.modelData.time > 0 ? root.w.age(line.modelData.time) : ""
            }
        }
    }

    Column {
        anchors.centerIn: parent
        width: parent.width
        visible: root.items.length === 0
        spacing: 10

        Txt {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            sub: true
            text: root.trouble ? root.w.tr(root.trouble) : root.feed ? root.w.tr("Loading") : root.w.tr("Which news? Give the address of a feed (RSS or Atom)")
        }
        Field {
            width: parent.width
            visible: !root.w.trial
            hint: "https://"
            onAccepted: text => root.w.set("feed", text.trim())
        }
    }
}
