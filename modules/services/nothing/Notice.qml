// SPDX-License-Identifier: GPL-3.0-or-later
// From: Face.qml of services and of store. What failed stays until it is closed, the rest goes by itself
pragma ComponentBehavior: Bound

import QtQuick
import "parts" as Parts

Rectangle {
    id: root

    property var ui: null
    property string offer: ""
    property string said: ""
    readonly property bool wrong: ui.model.error !== ""
    signal offered

    function say(what: string): void {
        root.said = what;
        gone.restart();
    }

    visible: wrong || said !== ""
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 20
    width: Math.min(words.x + words.implicitWidth + (wrong ? buttons.width + 38 : 22), parent.width - 32)
    height: words.height + 24
    radius: 20
    color: ui.text
    Accessible.role: Accessible.AlertMessage
    Accessible.name: words.text

    Connections {
        target: root.ui.model
        ignoreUnknownSignals: true

        function onSaid(what: string): void {
            root.say(what);
        }

        function onCopied(what: string): void {
            root.say(root.ui.model.tr("Copied"));
        }
    }

    Timer {
        id: gone

        interval: 2000
        onTriggered: root.said = ""
    }

    Rectangle {
        visible: root.wrong
        x: 18
        anchors.verticalCenter: parent.verticalCenter
        width: 8
        height: 8
        radius: 4
        color: root.ui.red
    }

    Parts.Words {
        id: words

        x: root.wrong ? 36 : 22
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - x - (root.wrong ? buttons.width + 38 : 22)
        ui: root.ui
        color: root.ui.base
        wrapMode: Text.Wrap
        maximumLineCount: 4
        text: root.wrong ? root.ui.model.error : root.said
    }

    Row {
        id: buttons

        visible: root.wrong
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        spacing: 18

        Said {
            visible: root.offer !== ""
            ui: root.ui
            text: root.offer
            onUsed: root.offered()
        }

        Said {
            ui: root.ui
            opacity: 0.6
            text: root.ui.model.tr("Close")
            onUsed: root.ui.model.error = ""
        }
    }

    component Said: Parts.Words {
        id: button

        signal used

        color: ui.base
        activeFocusOnTab: visible
        font.underline: activeFocus
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: used()
        Keys.onReturnPressed: used()

        MouseArea {
            anchors.fill: parent
            anchors.margins: -9
            onClicked: button.used()
        }
    }
}
