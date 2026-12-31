// SPDX-License-Identifier: GPL-3.0-or-later
// All shortcuts: search, and a click on one gives it another key. Look: the list of shortcuts in
// Microsoft PowerToys (Win + Shift + /), as cards of the Settings app.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"
import qs.pieces

WKeyPanel {
    id: root

    readonly property var source: root.services.shortcuts

    slot: "shortcuts"
    side: "middle"

    card: Rectangle {
        id: panel

        readonly property ShortcutChoice choice: ShortcutChoice {
            source: root.source
            open: root.open
            tr: root.tr
            typed: search.text
        }

        implicitWidth: Math.min(720, root.width - 32)
        implicitHeight: Math.min(680, root.height - 48)
        width: implicitWidth
        height: implicitHeight
        color: Looks.colors.bgPanelBody
        Component.onCompleted: search.forceActiveFocus()

        Keys.onPressed: event => panel.choice.press(event)

        // While waiting, the search box must not take the key
        Item {
            id: catcher

            focus: panel.choice.waiting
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
            model: panel.choice.model

            delegate: Rectangle {
                id: row

                required property var modelData

                width: ListView.view.width
                height: row.modelData.heading ? 44 : row.modelData.note !== "" ? 66 : 48
                radius: Looks.radius.medium
                color: row.modelData.heading ? "transparent" : area.pressed ? Looks.colors.bg2Active : area.containsMouse || row.modelData.asks !== "" ? Looks.colors.bg2Hover : Looks.colors.bg2
                border.width: row.modelData.heading ? 0 : 1
                border.color: Looks.colors.bg2Border

                WText {
                    x: row.modelData.heading ? 2 : 16
                    y: row.modelData.heading ? 18 : 24 - height / 2
                    width: parent.width - keys.width - 80
                    elide: Text.ElideRight
                    text: row.modelData.text
                    color: row.modelData.more ? Looks.colors.subfg : Looks.colors.fg
                    font.pixelSize: 14
                    font.weight: row.modelData.heading ? Looks.font.weight.strong : Looks.font.weight.regular
                }

                WText {
                    x: 16
                    y: 40
                    visible: row.modelData.note !== ""
                    text: row.modelData.note
                    color: Looks.dark ? "#ff99a4" : "#c42b1c"
                }

                MouseArea {
                    id: area

                    anchors.fill: parent
                    enabled: !row.modelData.heading
                    hoverEnabled: true
                    onClicked: {
                        panel.choice.choose(row.modelData.id);
                        if (panel.choice.waiting)
                            catcher.forceActiveFocus();
                    }
                }

                WPanelIconButton {
                    anchors.right: keys.left
                    anchors.rightMargin: 4
                    y: 8
                    implicitWidth: 32
                    implicitHeight: 32
                    visible: row.modelData.changed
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
                        visible: row.modelData.asks !== ""
                        height: 28
                        verticalAlignment: Text.AlignVCenter
                        text: row.modelData.asks
                        color: Looks.colors.accentText
                    }

                    Repeater {
                        model: row.modelData.keys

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
