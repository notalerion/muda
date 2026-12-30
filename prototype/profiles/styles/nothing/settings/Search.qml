// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/PrefsSearch.qml (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import ".."

Item {
    id: root

    property var kit: null
    property var strings: ({})
    property var entries: []

    readonly property var matches: {
        if (!root.visible)
            return [];
        const query = input.text.trim().toLowerCase().replace(/\s+/g, " ");
        if (query === "")
            return root.entries;
        const words = query.split(" ");
        const ranked = [];
        root.entries.forEach((entry, at) => {
            const name = `${entry.word} ${entry.label}`.toLowerCase();
            const more = String(entry.description ?? "").toLowerCase();
            if (!words.every(w => name.includes(w) || more.includes(w)))
                return;
            const label = entry.label.toLowerCase();
            const rank = label === query || entry.word.toLowerCase() === query ? 0 : name.startsWith(query) || label.startsWith(query) ? 1 : name.includes(query) ? 2 : 3;
            ranked.push({ entry, rank, at });
        });
        return ranked.sort((a, b) => a.rank - b.rank || a.at - b.at).map(r => r.entry);
    }

    signal picked(index: int)
    signal dismissed

    visible: false

    function open(text: string): void {
        input.text = text;
        input.cursorPosition = input.length;
        root.visible = true;
        results.currentIndex = 0;
        results.positionViewAtBeginning();
        input.forceActiveFocus();
    }

    function dismiss(): void {
        root.visible = false;
        root.dismissed();
    }

    function pick(entry: var): void {
        if (!entry)
            return;
        root.visible = false;
        root.picked(entry.origIndex);
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(root.kit?.bg ?? "#000000", (root.kit?.dark ?? true) ? 0.74 : 0.8)

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.dismiss()
            onWheel: wheel => wheel.accepted = true
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(32, parent.height * 0.13)
        width: Math.min(720, parent.width - 64)
        height: content.height + 56
        radius: 34
        color: root.kit?.plate ?? "#0e0e0e"
        border.width: 1
        border.color: root.kit?.trackBg ?? "#2a2a2a"

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: content

            x: 28
            y: 28
            width: parent.width - 56
            spacing: 16

            Rectangle {
                width: parent.width
                height: 64
                radius: 32
                color: root.kit?.tile ?? "#1a1a1a"

                SettingsIcon {
                    id: lens

                    x: 22
                    anchors.verticalCenter: parent.verticalCenter
                    name: "search"
                    size: 22
                    color: root.kit?.subfg ?? "#8c8c8c"
                    accentColor: root.kit?.accent ?? "#d71921"
                }
                TextInput {
                    id: input

                    anchors.left: lens.right
                    anchors.leftMargin: 16
                    anchors.right: parent.right
                    anchors.rightMargin: 22
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: root.kit?.fontFamily ?? "Space Grotesk"
                    font.pixelSize: 26
                    color: root.kit?.fg ?? "#f2f2f2"
                    selectionColor: root.kit?.accent ?? "#d71921"
                    clip: true
                    Accessible.name: hint.text
                    cursorDelegate: Rectangle {
                        width: 2
                        visible: input.activeFocus
                        color: root.kit?.accent ?? "#d71921"
                    }
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape)
                            root.dismiss();
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                            root.pick(root.matches[results.currentIndex]);
                        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab)
                            results.decrementCurrentIndex();
                        else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab)
                            results.incrementCurrentIndex();
                        else
                            return;
                        event.accepted = true;
                    }

                    Text {
                        id: hint

                        width: parent.width
                        visible: input.displayText === ""
                        text: String(root.strings?.searchPlaceholder ?? "")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font: input.font
                        color: root.kit?.subfg ?? "#8c8c8c"
                    }
                }
            }

            ListView {
                id: results

                width: parent.width
                height: Math.min(5, Math.max(1, count)) * 64
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: false
                highlightMoveDuration: 0
                model: root.matches
                onModelChanged: {
                    currentIndex = 0;
                    positionViewAtBeginning();
                }

                GlyphLabel {
                    anchors.centerIn: parent
                    visible: results.count === 0
                    text: root.kit?.tr("Nothing found. Try another word") ?? ""
                    px: 14
                    color: root.kit?.subfg ?? "#8c8c8c"
                }

                delegate: Rectangle {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool selected: ListView.isCurrentItem

                    width: results.width
                    height: 64
                    radius: 18
                    color: row.selected || over.hovered ? (root.kit?.tile ?? "#1a1a1a") : "transparent"

                    Rectangle {
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8
                        height: 8
                        radius: 4
                        visible: row.selected
                        color: root.kit?.fg ?? "#f2f2f2"
                    }
                    Column {
                        x: 42
                        width: parent.width - 62
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3

                        Text {
                            width: parent.width
                            text: row.modelData.label
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: root.kit?.monoFont ?? "Space Mono"
                            font.pixelSize: 20
                            font.letterSpacing: 2
                            color: root.kit?.fg ?? "#f2f2f2"
                        }
                        Text {
                            width: parent.width
                            text: row.modelData.description
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: root.kit?.fontFamily ?? "Space Grotesk"
                            font.pixelSize: 16
                            color: root.kit?.subfg ?? "#8c8c8c"
                        }
                    }
                    TapHandler {
                        onTapped: root.pick(row.modelData)
                    }
                    HoverHandler {
                        id: over

                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }
        }
    }
}
