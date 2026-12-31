// SPDX-License-Identifier: GPL-3.0-or-later
// From: Face.qml of services and of store. What failed stays until it is closed, the rest goes by itself
import QtQuick
import "../kit" as Kit

Rectangle {
    id: root

    property var ui: null
    property string said: ""
    readonly property bool wrong: ui.model.error !== ""
    default property alias tools: tools.data
    signal dismissed

    function say(what: string): void {
        root.said = what;
        gone.restart();
    }

    visible: wrong || said !== ""
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 16
    width: Math.min(words.implicitWidth + 68 + buttons.width, parent.width - 32)
    height: words.height + 28
    radius: 8
    color: wrong ? ui.badBack : ui.menu
    border.color: ui.stroke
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

        interval: 2500
        onTriggered: root.said = ""
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
    }

    Glyph {
        x: 16
        y: 14
        ui: root.ui
        name: root.wrong ? "failed" : "check"
        color: root.wrong ? root.ui.bad : root.ui.good
    }

    Kit.Words {
        id: words

        x: 44
        y: 14
        width: parent.width - x - buttons.width - 16
        ui: root.ui
        size: 14
        wrapMode: Text.Wrap
        maximumLineCount: 4
        text: root.ui.model.error || root.said
    }

    Row {
        id: buttons

        anchors.right: parent.right
        anchors.rightMargin: 6
        y: 7

        Row {
            id: tools
        }

        PushButton {
            visible: root.wrong
            ui: root.ui
            flat: true
            bare: true
            glyph: "dismiss"
            glyphSize: 12
            text: root.ui.model.tr("Close")
            onClicked: {
                root.ui.model.error = "";
                root.dismissed();
            }
        }
    }
}
