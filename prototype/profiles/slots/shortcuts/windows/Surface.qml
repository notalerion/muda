// SPDX-License-Identifier: GPL-3.0-or-later
// All shortcuts: search, and a click on one gives it another key. Look: the list of shortcuts in
// Microsoft PowerToys (Win + Shift + /), as cards of the Settings app.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

WKeyPanel {
    id: root

    readonly property var source: root.services.shortcuts

    slot: "shortcuts"
    side: "middle"
    onOpenChanged: {
        if (root.open)
            root.source.refresh();
        else if (root.source.waiting !== "")
            root.source.wait("");
    }

    card: Rectangle {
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

        implicitWidth: Math.min(720, root.width - 32)
        implicitHeight: Math.min(680, root.height - 48)
        width: implicitWidth
        height: implicitHeight
        color: Looks.colors.bgPanelBody
        Component.onCompleted: search.forceActiveFocus()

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
                    search.forceActiveFocus();
            }
        }

        WText {
            x: 24
            y: 20
            text: root.tr("Keyboard shortcuts")
            font.pixelSize: 20
            font.weight: Looks.font.weight.strong
        }

        WPanelIconButton {
            anchors.right: parent.right
            anchors.rightMargin: 12
            y: 16
            implicitWidth: 32
            implicitHeight: 32
            iconName: "dismiss"
            iconSize: 12
            genuine: true
            onClicked: root.dismiss()
        }

        WTextField {
            id: search

            x: 24
            y: 60
            width: parent.width - 48
            focus: true
            leftPadding: 34
            placeholderText: root.tr("Search shortcuts")

            FluentIcon {
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                icon: "search"
                implicitSize: 16
                color: Looks.colors.subfg
            }
        }

        WListView {
            id: list

            anchors {
                fill: parent
                topMargin: 104
                leftMargin: 24
                rightMargin: 24
            }
            bottomMargin: 20
            clip: true
            spacing: 3
            boundsBehavior: Flickable.StopAtBounds
            model: panel.found

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index
                // A second key for the same thing: its name stands once
                readonly property bool more: !row.heading && panel.found[row.index - 1]?.text === row.modelData.text
                readonly property bool heading: row.modelData.title !== undefined
                readonly property bool waiting: !row.heading && root.source.waiting === row.modelData.id

                width: ListView.view.width
                height: row.heading ? 44 : row.modelData.twin ? 66 : 48
                radius: Looks.radius.medium
                color: row.heading ? "transparent" : area.pressed ? Looks.colors.bg2Active : area.containsMouse || row.waiting ? Looks.colors.bg2Hover : Looks.colors.bg2
                border.width: row.heading ? 0 : 1
                border.color: Looks.colors.bg2Border

                WText {
                    x: row.heading ? 2 : 16
                    y: row.heading ? 18 : 24 - height / 2
                    width: parent.width - keys.width - 80
                    elide: Text.ElideRight
                    text: row.more ? root.tr("or") : root.tr(row.heading ? row.modelData.title : row.modelData.text)
                    color: row.more ? Looks.colors.subfg : Looks.colors.fg
                    font.pixelSize: 14
                    font.weight: row.heading ? Looks.font.weight.strong : Looks.font.weight.regular
                }

                WText {
                    x: 16
                    y: 40
                    visible: !row.heading && Boolean(row.modelData.twin)
                    text: root.tr("Also on this key: %1").replace("%1", row.modelData.twin === "?" ? root.tr("another program") : root.tr(row.modelData.twin ?? ""))
                    color: Looks.dark ? "#ff99a4" : "#c42b1c"
                }

                MouseArea {
                    id: area

                    anchors.fill: parent
                    enabled: !row.heading
                    hoverEnabled: true
                    onClicked: {
                        root.source.wait(row.waiting ? "" : row.modelData.id);
                        if (root.source.waiting !== "")
                            catcher.forceActiveFocus();
                    }
                }

                WPanelIconButton {
                    anchors.right: keys.left
                    anchors.rightMargin: 4
                    y: 8
                    implicitWidth: 32
                    implicitHeight: 32
                    visible: !row.heading && Boolean(row.modelData.changed)
                    iconName: "arrow-counterclockwise"
                    iconSize: 16
                    onClicked: root.source.reset(row.modelData.id)

                    WToolTip {
                        text: root.tr("Reset")
                    }
                }

                Row {
                    id: keys

                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: 10
                    spacing: 4

                    WText {
                        visible: row.waiting
                        height: 28
                        verticalAlignment: Text.AlignVCenter
                        text: root.tr("Press the new keys")
                        color: Looks.colors.accentText
                    }

                    Repeater {
                        model: row.heading || row.waiting ? [] : row.modelData.keys.length > 0 ? row.modelData.keys : ["–"]

                        Rectangle {
                            id: cap

                            required property string modelData

                            width: Math.max(28, capText.implicitWidth + 16)
                            height: 28
                            radius: Looks.radius.medium
                            color: row.modelData.changed ? Looks.colors.accent : Looks.colors.inputBg
                            border.width: 1
                            border.color: Looks.colors.bg2Border

                            WText {
                                id: capText

                                anchors.centerIn: parent
                                text: cap.modelData
                                color: row.modelData.changed ? Looks.colors.accentFg : Looks.colors.fg
                            }
                        }
                    }
                }
            }
        }
    }
}
