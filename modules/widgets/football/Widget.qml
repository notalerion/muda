// SPDX-License-Identifier: GPL-3.0-or-later
// openligadb.de: free, open data (ODbL), without a key. Mostly German leagues, the Champions League and national teams
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property string league: root.w.settings.league ?? ""
    property var matches: []
    property string heading: ""
    property string round: ""
    property string trouble: ""

    function read(): void {
        if (root.w.live && root.league !== "")
            root.w.ask(["football", root.league], 120, said => {
                root.trouble = said.ok ? "" : said.error;
                root.matches = said.matches ?? [];
                root.heading = said.title ?? "";
                root.round = said.round ?? "";
            });
    }

    onLeagueChanged: root.read()
    Component.onCompleted: root.read()

    Connections {
        target: root.w

        function onLiveChanged(): void {
            root.read();
        }
    }

    Rows {
        anchors.fill: parent
        model: root.matches

        delegate: Tile {
            id: line

            required property var modelData
            readonly property bool begun: line.modelData.time < Date.now()

            width: ListView.view.width
            height: 40

            Txt {
                x: 8
                width: parent.width / 2 - 44
                height: parent.height
                horizontalAlignment: Text.AlignRight
                text: line.modelData.home
            }
            Column {
                anchors.centerIn: parent

                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    strong: true
                    color: line.begun && !line.modelData.done ? root.w.look.accent : root.w.look.fg
                    text: line.begun ? line.modelData.score.join(" : ") : root.w.timeText(line.modelData.time)
                }
                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    sub: true
                    font.pixelSize: 10
                    text: line.begun && !line.modelData.done ? root.w.tr("Live") : root.w.locale.toString(new Date(line.modelData.time), "ddd d")
                }
            }
            Txt {
                x: parent.width / 2 + 36
                width: parent.width / 2 - 44
                height: parent.height
                text: line.modelData.away
            }
        }
    }

    Empty {
        visible: root.matches.length === 0
        icon: "sports_soccer"
        text: root.w.tr(root.trouble || "Loading")
    }
}
