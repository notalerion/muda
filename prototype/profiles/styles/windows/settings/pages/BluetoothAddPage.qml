// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

// Looks for devices as long as it is open
Page {
    id: root

    readonly property var bt: root.services?.bluetooth ?? null
    readonly property var found: (root.bt?.devices ?? []).filter(d => !d.paired && d.name)
    readonly property var pairing: root.bt?.pairing ?? null
    property string lastName: ""
    property string doneText: ""

    Component.onCompleted: {
        root.bt?.clearError();
        root.bt?.watch(true);
    }
    Component.onDestruction: root.bt?.watch(false)

    onPairingChanged: {
        if (root.pairing) {
            root.lastName = root.pairing.name;
            root.doneText = "";
        } else if (root.lastName !== "" && root.bt?.error === "" && root.bt.devices.some(d => d.paired && d.name === root.lastName)) {
            root.doneText = `${root.lastName}: ${root.tr("Your device is ready to go!")}`;
        }
    }

    Label {
        page: root
        width: root.width
        bottomPadding: 12
        wrapMode: Text.Wrap
        soft: true
        text: root.bt?.problemText || root.tr("Make sure your device is turned on and discoverable. Select a device below to connect.")
    }

    Card {
        page: root
        visible: root.pairing !== null

        Column {
            width: parent.width
            spacing: 12

            Label {
                page: root
                width: parent.width
                font.weight: Font.DemiBold
                text: root.pairing?.name ?? ""
                textFormat: Text.PlainText
            }
            Label {
                page: root
                width: parent.width
                wrapMode: Text.Wrap
                text: ({
                        confirm: root.pairing?.code ? root.tr("Does the device show the same code?") : root.tr("Allow this device to connect?"),
                        type: root.tr("Type this code on the device, then press Enter there."),
                        enter: root.tr("Enter the code that the device shows.")
                    })[root.pairing?.step ?? ""] ?? root.tr("Connecting...")
            }
            Label {
                page: root
                visible: text !== ""
                font.pixelSize: 28
                font.weight: Font.DemiBold
                font.letterSpacing: 3
                text: root.pairing?.code ?? ""
            }
            Field {
                id: code

                page: root
                visible: root.pairing?.step === "enter"
                onAccepted: yes.clicked()
            }
            Row {
                spacing: 8

                PushButton {
                    id: yes

                    page: root
                    primary: true
                    visible: ["confirm", "enter"].includes(root.pairing?.step)
                    text: root.pairing?.step === "enter" ? root.tr("OK") : root.tr("Yes")
                    onClicked: {
                        root.bt.answerPairing(root.pairing.step === "enter" ? code.text : true);
                        code.text = "";
                    }
                }
                PushButton {
                    page: root
                    text: root.pairing?.step === "confirm" ? root.tr("No") : root.tr("Cancel")
                    onClicked: root.bt.answerPairing(false)
                }
            }
        }
    }
    ErrorLabel {
        page: root
        width: root.width
        bottomPadding: 8
        text: root.bt?.error ?? ""
    }
    Label {
        page: root
        width: root.width
        visible: text !== "" && !root.pairing
        bottomPadding: 8
        text: root.doneText
    }

    Repeater {
        model: KeyedRows {
            objectProp: "id"
            rows: root.pairing ? [] : root.found
        }

        Rectangle {
            id: entry

            required property var modelData

            width: root.width
            height: 60
            radius: root.kit.cardRadius
            color: area.containsMouse ? root.kit.cardHover : root.kit.cardColor
            border.width: 1
            border.color: root.kit.cardBorderColor

            DeviceMark {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                page: root
                kind: entry.modelData.icon
                name: entry.modelData.name
            }
            Label {
                x: 62
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 16
                page: root
                text: entry.modelData.name
                textFormat: Text.PlainText
            }
            Tap {
                id: area

                anchors.fill: parent
                onClicked: root.bt.pair(entry.modelData.id)
            }
        }
    }
    Label {
        page: root
        visible: Boolean(root.bt?.enabled) && !root.pairing
        topPadding: 12
        soft: true
        text: root.bt?.discovering ? root.tr("Looking for devices...") : ""
    }
}
