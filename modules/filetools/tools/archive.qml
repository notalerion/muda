// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../parts"

Tool {
    id: archive

    property var items: []
    property bool locked: false
    property bool asks: false
    property bool loaded: false
    property string folder: ""
    property string password: ""
    // What lies in the folder that is open; archives often leave out the folders themselves
    readonly property var shown: {
        const seen = {};
        for (const item of archive.items) {
            if (!item.path.startsWith(archive.folder))
                continue;
            const rest = item.path.slice(archive.folder.length).replace(/\/$/, "");
            const name = rest.split("/")[0];
            if (name === "")
                continue;
            const inside = rest.length > name.length;
            const entry = seen[name] ?? { name, path: archive.folder + name, dir: false, size: 0, time: 0 };
            seen[name] = entry;
            entry.dir = entry.dir || inside || item.dir;
            entry.size += item.size;
            entry.time = Math.max(entry.time, item.time);
        }
        return Object.values(seen).sort((a, b) => b.dir - a.dir || a.name.localeCompare(b.name));
    }

    function sizeText(bytes: real): string {
        return Qt.locale().formattedDataSize(bytes, 1);
    }

    function read(): void {
        Desk.ask("look", { password: archive.password }, a => {
            archive.asks = Boolean(a.locked) && !a.ok;
            archive.locked = Boolean(a.locked);
            if (archive.asks)
                key.take();
            archive.items = a.items ?? [];
            archive.loaded = a.ok;
        });
    }

    title: Desk.first
    size: Qt.size(780, 600)
    showsFiles: false
    spacing: 12
    Component.onCompleted: read()

    RowLayout {
        visible: !archive.asks
        spacing: 10

        Push {
            implicitWidth: 40
            usable: archive.folder !== ""
            text: "↑"
            onClicked: archive.folder = archive.folder.replace(/[^/]+\/$/, "")
        }

        Word {
            Layout.fillWidth: true
            text: [Desk.first, ...archive.folder.split("/").filter(p => p)].join("  ›  ")
            elide: Text.ElideMiddle
        }
    }

    Card {
        Layout.fillWidth: true
        Layout.fillHeight: true

        Word {
            visible: !archive.asks && archive.shown.length === 0
            anchors.centerIn: parent
            soft: true
            text: archive.loaded ? Desk.tr("It is empty") : Desk.error ? "" : Desk.tr("Reading…")
        }

        Rows {
            id: list

            visible: !archive.asks
            anchors.fill: parent
            anchors.margins: 8
            model: archive.shown

            delegate: Rectangle {
                id: thing

                required property var modelData
                required property int index

                function enter(): void {
                    if (thing.modelData.dir)
                        archive.folder = `${thing.modelData.path}/`;
                    else if (!archive.locked || archive.password !== "")
                        Desk.ask("one", { item: thing.modelData.path, password: archive.password }, null);
                    else
                        Desk.error = Desk.tr("Type the password below first");
                }

                width: ListView.view.width
                height: Style.shape.control
                radius: Style.shape.small
                color: thingMouse.containsMouse ? Style.cardHover : "transparent"

                Image {
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    sourceSize: Qt.size(40, 40)
                    source: Quickshell.iconPath(thing.modelData.dir ? "folder" : /\.(png|jpe?g|webp|avif|heic|gif|svg)$/i.test(thing.modelData.name) ? "image-x-generic" : "text-x-generic", true)
                }

                Word {
                    x: 42
                    width: parent.width - 300
                    anchors.verticalCenter: parent.verticalCenter
                    text: thing.modelData.name
                    elide: Text.ElideMiddle
                }

                Word {
                    anchors.right: parent.right
                    anchors.rightMargin: 120
                    anchors.verticalCenter: parent.verticalCenter
                    soft: true
                    text: thing.modelData.time > 0 ? new Date(thing.modelData.time).toLocaleDateString(Qt.locale(), Locale.ShortFormat) : ""
                }

                Word {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    soft: true
                    text: archive.sizeText(thing.modelData.size)
                }

                MouseArea {
                    id: thingMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onDoubleClicked: thing.enter()
                }
            }
        }

        ColumnLayout {
            visible: archive.asks
            anchors.centerIn: parent
            width: 320
            spacing: 12

            Word {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Desk.tr("This archive has a password")
            }

            Entry {
                id: key

                Layout.fillWidth: true
                secret: true
                hint: Desk.tr("Password")
                onAccepted: {
                    archive.password = key.text;
                    archive.read();
                }
            }

            Push {
                Layout.alignment: Qt.AlignHCenter
                main: true
                text: Desk.tr("Open")
                onClicked: key.accepted()
            }
        }
    }

    Entry {
        visible: archive.locked && !archive.asks
        Layout.fillWidth: true
        secret: true
        hint: Desk.tr("Password of the files")
        text: archive.password
        onTextChanged: archive.password = text
    }

    Foot {
        visible: !archive.asks
        note: archive.loaded ? Desk.tr("%1 entries, %2 unpacked").arg(archive.items.length).arg(archive.sizeText(archive.items.reduce((sum, i) => sum + i.size, 0))) : ""
        go: Desk.tr("Unpack here")
        ready: archive.loaded && (!archive.locked || archive.password !== "")
        onDone: Desk.work("unpack", { password: archive.password })
    }
}
