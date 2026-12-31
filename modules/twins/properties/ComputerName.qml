// SPDX-License-Identifier: GPL-3.0-or-later
// The page Computer Name
// From: ../system.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Column {
    id: root

    required property var ui

    topPadding: 4
    leftPadding: 2
    spacing: 14

    Words {
        width: root.width - 4
        wrapMode: Text.Wrap
        ui: root.ui
        text: root.ui.tr("The following information identifies your computer on the network.")
    }

    Line {
        name: root.ui.tr("Computer description:")

        Field {
            value: root.ui.about
            input.maximumLength: 120
            onEdited: root.ui.about = text
        }
    }

    Line {
        name: root.ui.tr("Full computer name:")

        Words {
            visible: !root.ui.renaming
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            ui: root.ui
            text: root.ui.kept.host
        }

        Field {
            id: hostField

            visible: root.ui.renaming
            value: root.ui.host
            input.maximumLength: 63
            wrong: !root.ui.hostGood
            onEdited: root.ui.host = text
        }
    }

    Item {
        width: root.width - 4
        height: 40

        Words {
            width: parent.width - change.width - 16
            wrapMode: Text.Wrap
            ui: root.ui
            text: root.ui.tr("To rename this computer, click Change.")
        }

        PushButton {
            id: change

            anchors.right: parent.right
            ui: root.ui
            enabled: !root.ui.renaming
            text: root.ui.tr("Change...")
            onClicked: {
                root.ui.renaming = true;
                hostField.take();
            }
        }
    }

    component Line: Item {
        id: line

        property string name
        default property alias content: place.data

        width: root.width - 4
        height: 23

        Words {
            anchors.verticalCenter: parent.verticalCenter
            width: 132
            ui: root.ui
            text: line.name
        }

        Item {
            id: place

            x: 138
            width: parent.width - 138
            height: parent.height
        }
    }

    component Field: InputBox {
        anchors.fill: parent
        ui: root.ui
        size: 12
        pad: 5
        radius: 3
        color: root.ui.sheet.field
        border.color: wrong ? root.ui.look.shade("bad", "#c42b1c", "#c42b1c") : root.ui.sheet.edge
    }
}
