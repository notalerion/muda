// SPDX-License-Identifier: GPL-3.0-or-later
// From: settings/pages/HotspotPage.qml of the style windows, which alone had it; the rows of AddNetworkPage.qml beside it
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var spot: SettingsKit.services?.hotspot ?? null
    readonly property bool can: Boolean(root.spot?.available) && !root.spot.busy
    readonly property bool good: Boolean(root.spot?.goodName(called.text)) && (word.text === "" || root.spot.goodPassword(word.text))
    readonly property bool changed: word.text !== "" || called.text.trim() !== (root.spot?.name ?? "")
    property bool shown: false

    function showPassword(on: bool): void {
        root.shown = on;
        if (on)
            root.spot.reveal();
        else
            root.spot?.hide();
    }

    function send(): void {
        if (!root.can || !root.good || !root.changed)
            return;
        root.showPassword(false);
        root.spot.change(called.text, word.text);
        word.clear();
    }

    title: Tr.tr("Mobile hotspot")
    isSubPage: true
    Component.onDestruction: root.spot?.hide()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true

            ToggleRow {
                disabled: !root.can || !root.spot.radio
                icon.name: "hotspot"
                text: Tr.tr("Mobile hotspot")
                subtext: !root.spot?.available ? Tr.tr("No Wi-Fi adapter that can be a hotspot") : !root.spot.radio ? Tr.tr("Wi-Fi is turned off") : root.spot.busy ? Tr.tr("Please wait...") : Tr.tr("Share my internet connection with other devices over Wi-Fi")
                checked: Boolean(root.spot?.on)
                onToggled: root.spot.setOn(checked)
            }
        }

        NoteText {
            text: root.spot?.leaves ? Tr.tr("The adapter is connected to %1 and will leave it: it can't do both at once.").replace("%1", () => root.spot.leaves) : ""
            textFormat: Text.PlainText
        }

        NoteText {
            bad: true
            text: root.spot?.error ?? ""
        }

        Group {
            title: Tr.tr("Name and password")

            InfoRow {
                icon: "key"
                label: Tr.tr("Password")
                value: root.shown ? root.spot?.password || Tr.tr("Made when you turn it on") : "••••••••"
                actions: [{ text: root.shown ? Tr.tr("Hide") : Tr.tr("Show"), run: () => root.showPassword(!root.shown) }]
            }

            TextFieldRow {
                id: called

                enabled: root.can
                label: Tr.tr("Network name")
                errorText: Tr.tr("32 letters at most")
                validate: name => Boolean(root.spot?.goodName(name))
                value: root.spot?.name ?? ""
                onAccepted: word.takeKeys()
            }

            TextFieldRow {
                id: word

                enabled: root.can
                label: Tr.tr("New password")
                subtext: Tr.tr("Leave empty to keep it")
                errorText: Tr.tr("Password must be at least 8 characters")
                validate: words => words === "" || Boolean(root.spot?.goodPassword(words))
                secret: true
                onAccepted: root.send()
            }

            RowButton {
                visible: root.changed
                icon: "check"
                text: Tr.tr("Apply")
                disabled: !root.can || !root.good
                onClicked: root.send()
            }
        }
    }
}
