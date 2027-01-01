// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

// A network by its name, mostly one that does not show it
PageBase {
    id: root

    readonly property var net: SettingsKit.services?.network ?? null
    property string security: "wpa-psk"
    property bool busy: false
    property string problem: ""
    readonly property bool enterprise: root.security === "wpa-eap"
    readonly property bool secured: root.security !== "" && !root.enterprise
    readonly property bool ready: !root.busy && called.text.trim() !== "" && (!root.secured || key.text.length >= 8)

    function send(): void {
        if (!root.ready)
            return;
        if (root.enterprise) {
            key.clear();
            root.net.signInHidden(called.text.trim());
            root.nState.closeSubPage();
            return;
        }
        const word = root.secured ? key.text : "";
        key.clear();
        root.problem = "";
        root.busy = true;
        root.net.addNetwork(called.text.trim(), word, root.security, said => {
            root.busy = false;
            root.problem = said.error;
            if (said.success)
                root.nState.closeSubPage();
        });
    }

    title: Tr.tr("Add network")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        NoteText {
            text: Tr.tr("Enter the details below to manually connect to a network.")
        }

        Group {
            first: true

            TextFieldRow {
                id: called

                label: Tr.tr("Network name (SSID)")
                placeholderText: Tr.tr("e.g. MyHiddenNetwork")
                maximumLength: 32
                onAccepted: root.secured ? key.takeKeys() : root.send()
            }

            ChoiceRow {
                menuOnTop: true
                label: Tr.tr("Security")
                choices: [{ text: "WPA2", value: "wpa-psk" }, { text: "WPA3", value: "sae" }, { text: Tr.tr("Enterprise"), value: "wpa-eap" }, { text: Tr.trCtx("None (open)", "wifi security type"), value: "" }]
                value: root.security
                onPicked: value => root.security = value
            }

            TextFieldRow {
                id: key

                visible: root.secured
                label: Tr.tr("Password")
                subtext: Tr.tr("WPA passwords are at least 8 characters")
                errorText: Tr.tr("Password must be at least 8 characters")
                validate: words => words === "" || words.length >= 8
                secret: true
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
