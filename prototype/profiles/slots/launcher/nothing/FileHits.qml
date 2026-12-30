// SPDX-License-Identifier: GPL-3.0-or-later
// Files by name and by what they say: pills for kind and age, one line each, the hit below the name.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/nothing"

Item {
    id: root

    required property var services
    required property var pal
    required property var finder
    required property string family
    property int index: 0
    readonly property var hits: {
        const names = (root.finder?.names ?? []).map(f => ({ file: f, head: "names" }));
        return names.concat((root.finder?.texts ?? []).map(f => ({ file: f, head: "inside" })));
    }
    readonly property var current: root.hits[Math.min(root.index, root.hits.length - 1)]?.file ?? null

    signal opened()

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function move(by: int): void {
        root.index = Math.max(0, Math.min(root.hits.length - 1, root.index + by));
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
        height: 32
        contentWidth: pillRow.width
        clip: true

        Row {
            id: pillRow

            spacing: 4

            Repeater {
                model: root.finder?.kindNames ?? []

                Pill {
                    required property string modelData
                    required property int index

                    text: modelData
                    on: root.finder.kind === root.finder.kinds[index]
                    onClicked: root.finder.kind = root.finder.kinds[index]
                }
            }

            Pill {
                // One pill that goes on to the next age, so the row stays short
                text: root.finder?.ageNames[Math.max(0, root.finder.ages.indexOf(root.finder.since))] ?? ""
                on: (root.finder?.since ?? 0) > 0
                lined: true
                onClicked: root.finder.since = root.finder.ages[(root.finder.ages.indexOf(root.finder.since) + 1) % root.finder.ages.length]
            }
        }
    }

    ListView {
        id: list

        anchors {
            fill: parent
            topMargin: 40
        }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: ScriptModel {
            values: root.hits
        }
        section.property: "modelData.head"
        section.delegate: GlyphLabel {
            required property string section

            height: 28
            verticalAlignment: Text.AlignVCenter
            text: section === "inside" ? root.tr("inside files") : root.tr("names")
            px: 10
            color: root.pal.grey
        }

        delegate: Rectangle {
            id: row

            required property var modelData
            required property int index
            readonly property var file: modelData.file
            readonly property bool on: root.index === row.index

            width: list.width
            height: 54
            radius: 18
            color: row.on ? root.pal.s2 : "transparent"

            Rectangle {
                visible: row.on
                x: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 4
                height: 4
                radius: 2
                color: root.pal.accent
            }

            Image {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                width: 26
                height: 26
                sourceSize: Qt.size(52, 52)
                cache: false
                asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                source: root.services.apps.iconForAny(root.finder?.icons(row.file) ?? [])
            }

            Column {
                x: 58
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 120
                spacing: 2

                Text {
                    width: parent.width
                    text: row.file.name
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                    color: root.pal.fg
                    font.family: root.family
                    font.pixelSize: 14
                }

                Text {
                    width: parent.width
                    text: row.file.line || root.finder?.place(row.file) || ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.pal.grey
                    font.family: root.family
                    font.pixelSize: 12
                }
            }

            GlyphLabel {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                text: row.on ? root.tr("folder") : new Date(row.file.time).toLocaleDateString(Qt.locale(), Locale.ShortFormat)
                px: 10
                color: folderMouse.containsMouse ? root.pal.fg : root.pal.grey
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onEntered: root.index = row.index
                onClicked: root.start(row.file, false)
            }

            MouseArea {
                id: folderMouse

                anchors.right: parent.right
                width: 100
                height: parent.height
                hoverEnabled: true
                onEntered: root.index = row.index
                onClicked: root.start(row.file, true)
            }
        }
    }

    GlyphLabel {
        visible: root.hits.length === 0
        anchors.centerIn: list
        text: root.finder?.busy ? root.tr("looking inside files") : (root.finder?.words ?? "").length < 2 ? root.tr("type two letters") : root.tr("no matches")
        px: 11
        color: root.pal.grey
    }

    component Pill: Rectangle {
        id: pill

        property string text: ""
        property bool on: false
        property bool lined: false

        signal clicked()

        width: pillText.implicitWidth + 22
        height: 28
        radius: 14
        color: pill.on ? root.pal.fg : pillMouse.containsMouse ? root.pal.s2 : "transparent"
        border.width: pill.lined ? 1 : 0
        border.color: root.pal.s3

        GlyphLabel {
            id: pillText

            anchors.centerIn: parent
            text: root.tr(pill.text)
            px: 9
            color: pill.on ? root.pal.ink : root.pal.grey
        }

        MouseArea {
            id: pillMouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: pill.clicked()
        }
    }
}
