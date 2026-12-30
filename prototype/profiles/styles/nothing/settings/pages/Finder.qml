// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A row with a long list behind it: search, then press one. choices: [{ text, value }]
Column {
    id: root

    property var kit: null
    property string icon: ""
    property string title: ""
    property string sub: ""
    property var choices: []
    property var value: null
    property string otherText: ""
    // What the button says
    property string verb: root.tr("Change")
    property bool opened: false
    readonly property var found: {
        const q = search.text.trim().toLowerCase();
        return root.opened ? root.choices.filter(c => c.text.toLowerCase().includes(q)) : [];
    }

    signal picked(value: var)

    width: parent?.width ?? 0

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function pick(choice: var): void {
        root.opened = false;
        root.picked(choice.value);
    }

    onEnabledChanged: {
        if (!root.enabled)
            root.opened = false;
    }

    Line {
        id: line

        kit: root.kit
        icon: root.icon
        title: root.title
        sub: [root.choices.find(c => c.value === root.value)?.text ?? root.otherText, root.sub].filter(Boolean).join("\n")
        actions: [{
                text: root.opened ? root.tr("Cancel") : root.verb,
                off: !root.enabled || root.choices.length === 0,
                run: () => {
                    search.text = "";
                    root.opened = !root.opened;
                    if (root.opened)
                        search.input.forceActiveFocus();
                }
            }]
    }
    Entry {
        id: search

        kit: root.kit
        visible: root.opened
        title: root.tr("Search")
        onAccepted: {
            if (root.found.length > 0)
                root.pick(root.found[0]);
        }
    }
    ListView {
        id: list

        x: 18
        width: parent.width - 36
        height: 238
        visible: root.opened
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.found

        delegate: Rectangle {
            id: row

            required property var modelData
            required property int index
            readonly property bool chosen: row.modelData.value === root.value

            width: list.width
            height: 34
            radius: 8
            color: area.containsMouse ? (root.kit?.cardHover ?? "#1a1a1a") : "transparent"

            Text {
                x: 12
                width: parent.width - 40
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.text
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: (row.chosen || area.containsMouse ? root.kit?.fg : root.kit?.subfg) ?? "#8c8c8c"
                font.family: root.kit?.fontFamily ?? "Space Grotesk"
                font.pixelSize: 13
            }
            Rectangle {
                visible: row.chosen
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: root.kit?.accent ?? "#d71921"
            }
            Tap {
                id: area

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                listed: true
                onActiveFocusChanged: {
                    if (activeFocus)
                        list.positionViewAtIndex(row.index, ListView.Contain);
                }
                onClicked: event => {
                    root.pick(row.modelData);
                    if (!event)
                        line.nextItemInFocusChain(true)?.forceActiveFocus(Qt.TabFocusReason);
                }
            }
        }
    }
}
