// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/clip/Clip.qml (the rows `Entry`), filled from services.search
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

Item {
    id: root

    required property var services
    required property var finder
    property int index: 0
    property string chosenKey: ""
    readonly property var hits: {
        const under = (list, head) => (list ?? []).map(f => ({ key: `${head}:${f.path}:${f.line ?? ""}`, file: f, head: head }));
        return under(root.finder?.names, "names").concat(under(root.finder?.texts, "inside"));
    }
    readonly property var current: root.hits[Math.min(root.index, root.hits.length - 1)]?.file ?? null

    signal opened()

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    onHitsChanged: {
        if (root.chosenKey === "")
            return;
        const at = root.hits.findIndex(h => h.key === root.chosenKey);
        root.index = Math.max(0, at);
        if (at < 0)
            root.chosenKey = "";
    }

    function choose(at: int): void {
        root.index = at;
        root.chosenKey = root.hits[at]?.key ?? "";
    }

    function move(by: int): void {
        root.choose(Math.max(0, Math.min(root.hits.length - 1, root.index + by)));
        list.positionViewAtIndex(root.index, ListView.Contain);
    }

    function start(file: var, folder: bool): void {
        if (!file)
            return;
        if (folder)
            root.finder.show(file);
        else
            root.finder.open(file);
        root.opened();
    }

    Flickable {
        id: pills

        width: parent.width
        height: 38
        contentWidth: pillRow.width
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Row {
            id: pillRow

            spacing: 2

            Chip {
                text: root.tr(root.finder?.ageNames[Math.max(0, root.finder.ages.indexOf(root.finder.since))] ?? "")
                on: (root.finder?.since ?? 0) > 0
                onTapped: root.finder.since = root.finder.ages[(root.finder.ages.indexOf(root.finder.since) + 1) % root.finder.ages.length]
            }

            Repeater {
                model: root.finder?.kindNames ?? []

                Chip {
                    required property string modelData
                    required property int index

                    text: root.tr(modelData)
                    on: root.finder.kind === root.finder.kinds[index]
                    onTapped: root.finder.kind = root.finder.kinds[index]
                }
            }
        }
    }

    ListView {
        id: list

        anchors { fill: parent; topMargin: 52 }
        clip: true
        spacing: 4
        boundsBehavior: Flickable.StopAtBounds
        model: KeyedRows {
            objectProp: "key"
            rows: root.hits
        }

        delegate: Column {
            id: entry

            required property var modelData
            required property int index
            readonly property string head: entry.modelData.head

            Lb {
                visible: root.hits[entry.index - 1]?.head !== entry.head
                height: 34
                verticalAlignment: Text.AlignVCenter
                text: entry.head === "inside" ? root.tr("inside files") : root.tr("names")
            }

            Rectangle {
                id: row

                readonly property var file: entry.modelData.file
                readonly property bool on: root.index === entry.index

                width: list.width
                height: 64
                radius: Theme.corner(32)
                color: row.on ? Theme.fg : area.containsMouse ? Theme.s2 : "transparent"

                MouseArea {
                    id: area

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.start(row.file, false)
                }

                Rectangle {
                    id: dot

                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 48
                    height: 48
                    radius: 24
                    color: row.on ? (Theme.light ? Theme.s1 : Theme.ink) : Theme.tile("panels")

                    GlyphAppImage {
                        anchors.centerIn: parent
                        width: 28
                        height: 28
                        services: root.services
                        names: Array.from(root.finder?.icons(row.file) ?? [])
                        layer.enabled: true
                        layer.effect: Tone {}
                    }
                }

                Column {
                    anchors { left: dot.right; leftMargin: 14; right: folder.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 3

                    Text {
                        width: parent.width
                        text: row.file.name
                        textFormat: Text.PlainText
                        elide: Text.ElideMiddle
                        color: row.on ? Theme.ink : Theme.fg
                        font { family: Theme.ui; pixelSize: 15; weight: Font.Medium }
                    }

                    Text {
                        width: parent.width
                        text: row.file.line || root.finder?.place(row.file) || ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: row.on ? Theme.ink : Theme.grey
                        font { family: Theme.ui; pixelSize: 12 }
                    }
                }

                Rectangle {
                    id: folder

                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    width: folderText.width + 32
                    height: 48
                    radius: 24
                    color: "transparent"

                    Lb {
                        id: folderText

                        anchors.centerIn: parent
                        text: row.on || area.containsMouse || folderTap.containsMouse ? root.tr("folder") : new Date(row.file.time).toLocaleDateString(Qt.locale(), Locale.ShortFormat)
                        px: 10
                        color: row.on ? Theme.ink : Theme.grey
                    }

                    Tap {
                        id: folderTap

                        activeFocusOnTab: false
                        onTapped: root.start(row.file, true)
                    }
                }
            }
        }
    }

    Lb {
        visible: root.hits.length === 0
        anchors.centerIn: list
        text: root.finder?.busy ? root.tr("looking inside files") : (root.finder?.words ?? "").length < 2 ? root.tr("type two letters") : root.tr("no matches")
    }
}
