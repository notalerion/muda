// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import ".."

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

    // What begins with the words comes first
    function matching(words: string): var {
        if (words === "")
            return root.choices;
        const found = root.choices.filter(c => c.text.toLowerCase().includes(words));
        return [...found.filter(c => c.text.toLowerCase().startsWith(words)), ...found.filter(c => !c.text.toLowerCase().startsWith(words))];
    }

    implicitWidth: Math.max(132, Math.min(300, label.implicitWidth + 44))
    implicitHeight: 32
    radius: 4
    opacity: root.enabled ? 1 : 0.4
    color: (area.pressed ? root.page?.kit?.cardPressed : area.containsMouse ? root.page?.kit?.cardHover : root.page?.kit?.inputBg) ?? "#2d2d2d"
    border.width: 1
    border.color: (list.visible ? root.page?.kit?.accent : root.page?.kit?.inputBorder) ?? "#3d3d3d"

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
        color: root.page?.kit?.subfg ?? "#c5c5c5"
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
            const at = Math.max(0, every.model.findIndex(c => c.value === root.value));
            every.positionViewAtIndex(at, ListView.Center);
            if (list.byKeys && !root.long)
                every.itemAtIndex(at)?.area.forceActiveFocus();
        }

        background: Rectangle {
            radius: 8
            color: root.page?.kit?.flyoutBg ?? "#2c2c2c"
            border.width: 1
            border.color: root.page?.kit?.inputBorder ?? "#3d3d3d"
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

                delegate: Rectangle {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property alias area: over
                    readonly property bool chosen: !root.verb && row.modelData.value === root.value

                    width: every.width
                    height: 36
                    radius: 4
                    color: row.chosen || over.containsMouse ? (root.page?.kit?.navHover ?? "#0fffffff") : "transparent"

                    Rectangle {
                        visible: row.chosen
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: 16
                        radius: 1.5
                        color: root.page?.kit?.accent ?? "#4cc2ff"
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
