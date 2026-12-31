// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import ".."
import qs.pieces

// The box of a long choice: a list that scrolls, with a search when it is long. choices: [{ text, value }]
Rectangle {
    id: root

    property var page: null
    property var choices: []
    property var value: null
    // Shown when the value is not one of the choices, or always with `verb`
    property string otherText: ""
    property bool verb: false
    readonly property bool long: root.choices.length > 12

    signal picked(value: var)

    function matching(words: string): var {
        return Find.findBest(root.choices, words, c => c.text);
    }

    implicitWidth: Math.max(132, Math.min(300, label.implicitWidth + 44))
    implicitHeight: 32
    radius: 4
    opacity: root.enabled ? 1 : 0.4
    color: area.pressed ? root.page.kit.cardPressed : area.containsMouse ? root.page.kit.cardHover : root.page.kit.inputBg
    border.width: 1
    border.color: list.visible ? root.page.kit.accent : root.page.kit.inputBorder

    Label {
        id: label

        x: 12
        width: parent.width - 42
        anchors.verticalCenter: parent.verticalCenter
        page: root.page
        text: (root.verb ? "" : root.choices.find(c => c.value === root.value)?.text) || root.otherText
    }
    SettingsIcon {
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        name: "chevron_down"
        size: 12
        color: root.page.kit.subfg
    }
    Tap {
        id: area

        anchors.fill: parent
        onClicked: event => {
            list.byKeys = !event;
            list.visible ? list.close() : list.open();
        }
    }

    Controls.Popup {
        id: list

        // The keyboard goes in, and back to the box at the end
        property bool byKeys: false

        onClosed: {
            if (list.byKeys)
                area.forceActiveFocus();
        }

        x: root.width - width
        y: root.height + 4
        margins: 8
        padding: 4
        width: Math.max(root.width, root.long ? 340 : 160)
        focus: true
        closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutsideParent
        onOpened: {
            search.text = "";
            if (root.long)
                search.input.forceActiveFocus();
            every.positionViewAtIndex(every.chosenAt(), ListView.Center);
            if (root.long)
                return;
            if (list.byKeys)
                every.enter();
            else
                every.forceActiveFocus(Qt.PopupFocusReason);
        }

        background: Rectangle {
            radius: 8
            color: root.page.kit.flyoutBg
            border.width: 1
            border.color: root.page.kit.inputBorder
        }
        contentItem: Column {
            spacing: 4

            SearchBox {
                id: search

                visible: root.long
                page: root.page
                width: parent.width
                hint: root.page?.tr("Search") ?? ""
                onAccepted: {
                    if (every.count > 0)
                        every.take(every.model[0].value);
                }
            }
            ListView {
                id: every

                function chosenAt(): int {
                    return Math.max(0, every.model.findIndex(c => c.value === root.value));
                }

                function enter(): void {
                    every.itemAtIndex(every.chosenAt())?.area.forceActiveFocus(Qt.TabFocusReason);
                }

                function take(value: var): void {
                    list.close();
                    root.picked(value);
                }

                width: parent.width
                height: Math.min(contentHeight, 320)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: list.visible ? root.matching(root.long ? search.text.trim().toLowerCase() : "") : []
                Controls.ScrollBar.vertical: Controls.ScrollBar {}
                Keys.onUpPressed: every.enter()
                Keys.onDownPressed: every.enter()

                delegate: Rectangle {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property alias area: over
                    readonly property bool chosen: !root.verb && row.modelData.value === root.value

                    width: every.width
                    height: 36
                    radius: 4
                    color: row.chosen || over.containsMouse ? root.page.kit.navHover : "transparent"

                    Rectangle {
                        visible: row.chosen
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: 16
                        radius: 1.5
                        color: root.page.kit.accent
                    }
                    Label {
                        x: 12
                        width: parent.width - 24
                        anchors.verticalCenter: parent.verticalCenter
                        page: root.page
                        text: row.modelData.text
                    }
                    Tap {
                        id: over

                        listed: true
                        onActiveFocusChanged: {
                            if (activeFocus)
                                every.positionViewAtIndex(row.index, ListView.Contain);
                        }

                        anchors.fill: parent
                        onClicked: every.take(row.modelData.value)
                    }
                }
            }
        }
    }
}
