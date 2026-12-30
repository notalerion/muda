// SPDX-License-Identifier: GPL-3.0-or-later
// All shortcuts: search, and a click on a key gives it another one. The default style uses it too.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing"

KeyPanel {
    id: root

    readonly property var source: root.services.shortcuts

    slot: "shortcuts"
    onOpenChanged: {
        if (root.open)
            root.source.refresh();
        else if (root.source.waiting !== "")
            root.source.wait("");
    }

    card: Item {
        id: panel

        readonly property var found: {
            const words = search.text.toLowerCase().split(/\s+/).filter(Boolean);
            const out = [];
            for (const group of root.source.groups) {
                const own = root.source.list.filter(e => e.group === group && words.every(w => `${root.tr(e.text)} ${e.keys.join(" ")}`.toLowerCase().includes(w)));
                if (own.length > 0)
                    out.push({ title: group }, ...own);
            }
            return out;
        }

        width: Math.min(720, root.width - 32)
        height: Math.min(680, root.height - 80)
        focus: true
        Component.onCompleted: search.input.forceActiveFocus()

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: event => {
            if (root.source.waiting !== "") {
                root.source.pressed(event);
                event.accepted = true;
            } else if (event.key === Qt.Key_Escape) {
                root.dismiss();
                event.accepted = true;
            }
        }

        // While waiting, the search box must not take the key
        Item {
            id: catcher

            focus: root.source.waiting !== ""
            onFocusChanged: {
                if (!catcher.focus)
                    search.input.forceActiveFocus();
            }
        }

        KeyText {
            x: 24
            y: 28
            tokens: root.tokens
            text: root.tr("Shortcuts")
            color: root.theme.fg
            px: 14
        }

        KeySearch {
            id: search

            anchors.right: parent.right
            anchors.rightMargin: 20
            y: 18
            width: 300
            tokens: root.tokens
            theme: root.theme
            hint: root.tr("Search")
        }

        ListView {
            id: list

            anchors {
                fill: parent
                topMargin: 74
                leftMargin: 20
                rightMargin: 20
                bottomMargin: 20
            }
            clip: true
            spacing: 4
            model: panel.found
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index
                // A second key for the same thing: its name stands once
                readonly property bool more: !row.heading && panel.found[row.index - 1]?.text === row.modelData.text
                readonly property bool heading: row.modelData.title !== undefined
                readonly property bool waiting: !row.heading && root.source.waiting === row.modelData.id

                width: ListView.view.width
                height: row.heading ? 34 : row.modelData.twin ? 64 : 46
                radius: 16
                color: row.heading ? "transparent" : rowArea.containsMouse || row.waiting ? root.theme.s3 : root.theme.s2

                KeyText {
                    x: row.heading ? 4 : 16
                    y: row.heading ? 14 : 23 - height / 2
                    width: parent.width - keys.width - 90
                    elide: Text.ElideRight
                    tokens: root.tokens
                    text: row.more ? root.tr("or") : root.tr(row.heading ? row.modelData.title : row.modelData.text)
                    color: row.heading || row.more ? root.theme.grey : root.theme.fg
                    px: row.heading ? 10 : 12
                }

                KeyText {
                    x: 16
                    y: 40
                    visible: !row.heading && Boolean(row.modelData.twin)
                    tokens: root.tokens
                    text: root.tr("Also on this key: %1").replace("%1", row.modelData.twin === "?" ? root.tr("another program") : root.tr(row.modelData.twin ?? ""))
                    color: root.theme.danger
                    px: 9
                }

                MouseArea {
                    id: rowArea

                    anchors.fill: parent
                    enabled: !row.heading
                    hoverEnabled: true
                    onClicked: {
                        root.source.wait(row.waiting ? "" : row.modelData.id);
                        if (root.source.waiting !== "")
                            catcher.forceActiveFocus();
                    }
                }

                KeyIcon {
                    anchors.right: keys.left
                    anchors.rightMargin: 4
                    y: 5
                    visible: !row.heading && Boolean(row.modelData.changed)
                    tokens: root.tokens
                    theme: root.theme
                    name: "update"
                    symbol: "undo"
                    size: 14
                    onPressed: root.source.reset(row.modelData.id)
                }

                Row {
                    id: keys

                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: 9
                    spacing: 4

                    KeyText {
                        visible: row.waiting
                        height: 28
                        verticalAlignment: Text.AlignVCenter
                        tokens: root.tokens
                        text: root.tr("Press the new keys")
                        color: root.theme.accent
                        px: 11
                    }

                    Repeater {
                        model: row.heading || row.waiting ? [] : row.modelData.keys.length > 0 ? row.modelData.keys : ["–"]

                        Rectangle {
                            id: cap

                            required property string modelData

                            width: Math.max(28, capText.implicitWidth + 16)
                            height: 28
                            radius: 8
                            color: root.theme.bg
                            border.width: 1
                            border.color: root.theme.mute

                            KeyText {
                                id: capText

                                anchors.centerIn: parent
                                tokens: root.tokens
                                text: cap.modelData
                                color: root.theme.fg
                                px: 11
                            }
                        }
                    }
                }
            }
        }
    }
}
