// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var privacy: SettingsKit.services?.privacy ?? null
    readonly property var entry: root.privacy?.secrets?.find(s => s.id === root.nState.selectedSecret) ?? null
    readonly property bool readable: root.entry !== null && root.privacy.shownId === root.entry.id

    property string typed

    function show(): void {
        if (root.typed === "" || root.privacy.checking)
            return;
        root.privacy.reveal(root.entry.id, root.typed);
        root.typed = "";
        password.clear();
    }

    onEntryChanged: {
        if (!root.entry)
            root.nState.closeSubPage();
    }

    title: root.entry?.label || Tr.tr("Without a name")
    isSubPage: true
    Component.onCompleted: {
        if (root.privacy)
            root.privacy.error = "";
    }
    Component.onDestruction: root.privacy?.hide()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true

            InfoRow {
                label: Tr.tr("User name")
                value: root.entry?.user || "-"
            }

            InfoRow {
                label: Tr.tr("Address or app")
                value: root.entry?.where || "-"
            }

            InfoRow {
                label: Tr.tr("Changed")
                value: root.entry?.changed > 0 ? new Date(root.entry.changed).toLocaleDateString(Tr.locale, Locale.ShortFormat) : "-"
            }

            InfoRow {
                label: Tr.tr("Password")
                subtext: root.readable ? Tr.tr("Hides after 15 seconds") : ""
                value: root.readable ? "" : "••••••••"
            }

            TextEdit {
                id: secret

                visible: root.readable
                leftPadding: SettingsKit.numberValue("notePadding", Tokens.padding.largeIncreased)
                rightPadding: leftPadding
                topPadding: Tokens.padding.small
                bottomPadding: Tokens.padding.medium
                readOnly: true
                selectByMouse: true
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.WrapAnywhere
                text: root.readable ? root.privacy.shownText : ""
                color: SettingsKit.colorValue("fg", Colours.palette.onSurface)
                selectionColor: SettingsKit.colorValue("accent", Colours.palette.primary)
                font.family: "monospace"
                font.pixelSize: 14

                RowPlace {
                    row: secret
                }

                HoverHandler {
                    cursorShape: Qt.IBeamCursor
                }
            }
        }

        Group {
            title: Tr.tr("Show it")

            TextFieldRow {
                id: password

                visible: !root.readable
                enabled: !root.privacy?.checking
                secret: true
                label: Tr.tr("The password you sign in with")
                onValueEdited: value => root.typed = value
                onAccepted: root.show()
            }

            RowButton {
                icon: root.readable ? "visibility_off" : "visibility"
                text: root.readable ? Tr.tr("Hide the password") : root.privacy?.checking ? Tr.tr("One moment...") : Tr.tr("Show the password")
                disabled: !root.readable && (root.typed === "" || Boolean(root.privacy?.checking))
                onClicked: root.readable ? root.privacy.hide() : root.show()
            }

            ConfirmRow {
                action: Tr.tr("Remove")
                question: Tr.tr("Press again to remove it")
                subtext: Tr.tr("The app that saved it will ask you again")
                onConfirmed: root.privacy.removeSecret(root.entry.id)
            }
        }

        NoteText {
            bad: true
            text: root.privacy?.error ?? ""
        }
    }
}
