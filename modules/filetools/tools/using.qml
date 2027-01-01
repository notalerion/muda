// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Models
import "../parts"

Tool {
    id: using

    property var found: []
    property int unseen: 0
    property bool loaded: false

    function read(): void {
        Desk.ask("using", {}, a => {
            using.found = a.found ?? [];
            using.unseen = a.unseen ?? 0;
            using.loaded = true;
        });
    }

    title: Desk.tr("What is using this?")
    spacing: 12
    Component.onCompleted: read()

    Card {
        Layout.fillWidth: true
        Layout.fillHeight: true

        Word {
            visible: using.found.length === 0
            anchors.centerIn: parent
            soft: true
            text: using.loaded ? Desk.tr("No program of yours is using it") : Desk.tr("Looking…")
        }

        Rows {
            anchors.fill: parent
            anchors.margins: 8
            model: using.found

            delegate: Item {
                id: program

                required property var modelData
                readonly property string name: program.modelData.app || program.modelData.name
                property bool asked: false

                width: ListView.view.width
                height: 58

                Image {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    height: 28
                    sourceSize: Qt.size(56, 56)
                    source: Pictures.program(program.name, ProgramFiles.revision >= 0 ? ProgramFiles.heuristicLookup(program.name)?.icon ?? "" : "") || Pictures.generic
                }

                Column {
                    x: 54
                    width: parent.width - 190
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Word {
                        width: parent.width
                        text: program.modelData.title || program.modelData.name
                    }

                    Word {
                        width: parent.width
                        soft: true
                        elide: Text.ElideMiddle
                        text: `${program.modelData.name} · ${program.modelData.files.length > 1 ? Desk.tr("%1 files").arg(program.modelData.files.length) : Desk.nameOf(program.modelData.files[0])}`
                    }
                }

                Push {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    main: program.asked
                    text: program.asked ? Desk.tr("Really close?") : Desk.tr("Close it")
                    onClicked: {
                        if (!program.asked) {
                            program.asked = true;
                            return;
                        }
                        Desk.ask("close", { pid: program.modelData.pid, started: program.modelData.started }, () => again.restart());
                    }
                }
            }
        }

        Timer {
            id: again

            interval: 700
            onTriggered: using.read()
        }
    }

    Foot {
        note: using.unseen > 0 ? (using.unseen === 1 ? Desk.tr("1 program of the system cannot be looked into") : Desk.tr("%1 programs of the system cannot be looked into").arg(using.unseen)) : ""

        Push {
            text: Desk.tr("Look again")
            onClicked: using.read()
        }
    }
}
