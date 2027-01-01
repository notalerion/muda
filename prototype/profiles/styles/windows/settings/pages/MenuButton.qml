// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import QtQuick.Controls as Controls
import ".."

// A button without a frame that opens a menu: the three dots of a row, "Sort by: Name".
// choices: [{ text, value, enabled }]; without any it is a plain button
Rectangle {
    id: root

    property var page: null
    property string label: ""
    property string icon: ""
    property var choices: []
    // The chosen one, for a menu that is a choice
    property var value: null

    signal picked(value: var)

    readonly property string chosen: root.choices.find(c => c.value === root.value)?.text ?? ""

    implicitWidth: root.icon !== "" ? 32 : words.width + 24
    implicitHeight: 32
    radius: 4
    color: area.pressed || menu.visible ? root.page.kit.cardPressed : area.containsMouse ? root.page.kit.navHover : "transparent"

    SettingsIcon {
        anchors.centerIn: parent
        name: root.icon
        size: 16
        color: root.page.kit.fg
    }

    Row {
        id: words

        x: 12
        anchors.verticalCenter: parent.verticalCenter
        visible: root.icon === ""
        spacing: 6

        Label {
            page: root.page
            soft: true
            text: root.label
        }
        Label {
            page: root.page
            text: root.chosen
        }
        SettingsIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: "chevron_down"
            size: 12
            color: root.page.kit.subfg
        }
    }

    TapArea {
        id: area

        anchors.fill: parent
        onClicked: event => {
            menu.byKeys = !event;
            if (root.choices.length === 0)
                root.picked(null);
            else if (menu.visible)
                menu.close();
            else
                menu.open();
        }
    }

    Controls.Popup {
        id: menu

        // The keyboard goes in, and back to the button at the end
        property bool byKeys: false

        onOpened: {
            if (menu.byKeys)
                lines.enter();
            else
                lines.forceActiveFocus(Qt.PopupFocusReason);
        }
        onClosed: {
            if (menu.byKeys)
                area.forceActiveFocus();
        }

        x: root.width - width
        y: root.height + 4
        // Stays inside the window, so near its lower edge it opens upwards
        margins: 8
        padding: 4
        width: 200
        focus: true
        closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutsideParent

        background: Rectangle {
            radius: 8
            color: root.page.kit.flyoutBg
            border.width: 1
            border.color: root.page.kit.windowBorder
        }

        contentItem: Column {
            id: lines

            function enter(): void {
                lines.nextItemInFocusChain(true)?.forceActiveFocus(Qt.TabFocusReason);
            }

            Keys.onUpPressed: lines.enter()
            Keys.onDownPressed: lines.enter()

            Repeater {
                model: root.choices

                Rectangle {
                    id: choice

                    required property var modelData
                    readonly property bool usable: choice.modelData.enabled !== false
                    readonly property bool selected: root.value !== null && choice.modelData.value === root.value

                    width: 192
                    height: 34
                    radius: 4
                    color: choice.selected || (choice.usable && over.containsMouse) ? root.page.kit.navHover : "transparent"

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: choice.selected
                        width: 3
                        height: 16
                        radius: 2
                        color: root.page.kit.accent
                    }
                    Label {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 20
                        page: root.page
                        opacity: choice.usable ? 1 : 0.36
                        text: choice.modelData.text
                    }
                    TapArea {
                        id: over

                        listed: true

                        anchors.fill: parent
                        onClicked: {
                            if (!choice.usable)
                                return;
                            menu.close();
                            root.picked(choice.modelData.value);
                        }
                    }
                }
            }
        }
    }
}
