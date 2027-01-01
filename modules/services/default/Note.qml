// SPDX-License-Identifier: GPL-3.0-or-later
// From: Face.qml of services and of store. What failed, what was copied, what is done
import QtQuick
import "../kit" as Kit

Rectangle {
    id: root

    property var look: null
    property var model: null
    property string offer: ""
    property bool bad: false
    readonly property real buttons: bad ? 40 + (help.visible ? help.width + 8 : 0) : 0
    signal offered

    width: Math.min(words.implicitWidth + 40 + buttons, parent.width - 40)
    height: words.height + 28
    radius: 16
    visible: opacity > 0
    opacity: said.text === "" ? 0 : 1
    color: look.tone("inverseSurface", "#e0e3e8", "#2d3135")
    Accessible.role: Accessible.AlertMessage
    Accessible.name: words.text

    Kit.Said {
        id: said

        model: root.model
        interval: root.bad ? 9000 : 1800
        onTextChanged: {
            if (text === "") {
                root.model.error = "";
                return;
            }
            words.text = text;
            root.bad = text === root.model.error;
        }
    }

    Connections {
        target: root.model

        function onErrorChanged(): void {
            if (root.model.error)
                said.say(root.model.error);
            else if (root.bad)
                said.text = "";
        }
    }

    Behavior on opacity {
        NumberAnimation {
            duration: root.look.time(200)
        }
    }

    Words {
        id: words

        x: 20
        anchors.verticalCenter: parent.verticalCenter
        width: root.width - 40 - root.buttons
        look: root.look
        wrapMode: Text.Wrap
        color: root.look.tone("inverseOnSurface", "#2d3135", "#eff1f6")
    }

    Press {
        id: help

        visible: root.bad && root.offer !== ""
        anchors.right: parent.right
        anchors.rightMargin: 48
        anchors.verticalCenter: parent.verticalCenter
        implicitHeight: 32
        look: root.look
        ink: words.color
        text: root.offer
        onClicked: root.offered()
    }

    Press {
        visible: root.bad
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        implicitHeight: 32
        look: root.look
        ink: words.color
        icon: "close"
        says: root.model.tr("Close")
        onClicked: said.text = ""
    }
}
