// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

// A mobile network or PPPoE
PageBase {
    id: root

    readonly property var net: SettingsKit.services?.network ?? null
    readonly property var cable: (root.net?.cards ?? []).find(c => c.kind === "ethernet") ?? null
    property string kind: root.net?.hasModem || !root.cable ? "gsm" : "pppoe"
    readonly property bool mobile: root.kind === "gsm"
    property bool busy: false
    property string problem: ""
    readonly property bool ready: !root.busy && (root.mobile ? root.isPin(pin.text) : user.text.trim() !== "")

    function isPin(words: string): bool {
        return words === "" || /^\d{4,8}$/.test(words);
    }

    function send(): void {
        if (!root.ready)
            return;
        const data = {
            type: root.kind,
            name: called.text.trim(),
            card: root.mobile ? "" : root.cable?.id ?? "",
            apn: apn.text.trim(),
            user: user.text.trim(),
            password: word.text,
            pin: root.mobile ? pin.text : ""
        };
        word.clear();
        pin.clear();
        root.problem = "";
        root.busy = true;
        root.net.dial(data, said => {
            root.busy = false;
            root.problem = said.error;
            if (said.success)
                root.nState.closeSubPage();
        });
    }

    title: Tr.tr("Add a connection")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        Group {
            first: true

            ChipRow {
                label: Tr.tr("Kind")
                choices: [{ text: Tr.tr("Mobile network"), value: "gsm" }, { text: "PPPoE", value: "pppoe" }]
                value: root.kind
                onPicked: value => root.kind = value
            }

            TextFieldRow {
                id: called

                label: Tr.tr("Connection name")
                onAccepted: root.mobile ? apn.takeKeys() : user.takeKeys()
            }

            TextFieldRow {
                id: apn

                visible: root.mobile
                label: "APN"
                subtext: Tr.tr("Empty: found by itself")
                onAccepted: user.takeKeys()
            }

            TextFieldRow {
                id: user

                label: Tr.tr("User name")
                onAccepted: word.takeKeys()
            }

            TextFieldRow {
                id: word

                label: Tr.tr("Password")
                secret: true
                onAccepted: root.mobile ? pin.takeKeys() : root.send()
            }

            TextFieldRow {
                id: pin

                visible: root.mobile
                label: Tr.tr("PIN of the SIM card")
                secret: true
                validate: root.isPin
                onAccepted: root.send()
            }
        }

        NoteText {
            bad: root.problem !== ""
            text: root.problem || (root.busy ? Tr.tr("Connecting...") : "")
        }

        FormButtons {
            nState: root.nState
            accept: Tr.tr("Connect")
            ready: root.ready
            onAccepted: root.send()
        }
    }
}
