// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common
import qs.pieces

// Phones, and who may send to this computer
PageBase {
    id: root

    readonly property var near: SettingsKit.services?.near ?? null
    readonly property var devices: root.near?.devices ?? []

    title: Tr.tr("Phone & nearby")
    Component.onCompleted: root.near?.hold(true)
    Component.onDestruction: root.near?.hold(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            bad: true
            text: root.near?.shut ? Tr.tr("Closed in the mode Strict of Security.") : root.near?.error ?? ""
        }

        SectionHeader {
            first: true
            text: Tr.tr("Phones")
        }

        ToggleRow {
            first: true
            last: !root.near?.phoneOn
            enabled: Boolean(root.near?.phoneInstalled) && !root.near?.shut
            text: Tr.tr("Connect phones")
            subtext: root.near?.phoneInstalled ? Tr.tr("With the free app KDE Connect, in your own network") : Tr.tr("%1 is not installed.").arg("kdeconnect")
            checked: Boolean(root.near?.phoneOn)
            onToggled: root.near.setPhone(checked)
        }

        Repeater {
            model: KeyedRows {
                objectProp: "id"
                rows: root.near?.phoneOn ? root.devices : []
            }

            RowButton {
                required property var modelData

                icon: root.near.iconOf(modelData.type)
                text: modelData.name
                subtext: root.near.lineOf(modelData)
                trailingIcon: modelData.paired ? "chevron_right" : modelData.waits ? "close" : modelData.asks ? "check" : "add"
                onClicked: {
                    if (modelData.paired) {
                        root.nState.nearDevice = modelData.id;
                        root.nState.openSubPage(1);
                    } else if (modelData.asks) {
                        root.near.answerPair(modelData.id, true);
                    } else if (modelData.waits) {
                        root.near.answerPair(modelData.id, false);
                    } else {
                        root.near.pair(modelData.id);
                    }
                }
            }
        }

        RowButton {
            visible: Boolean(root.near?.phoneOn && root.near.walled)
            icon: "lock_open"
            text: Tr.tr("Let phones in")
            subtext: Tr.tr("The firewall of this computer keeps phones out.")
            onClicked: root.near.openWall()
        }

        RowButton {
            visible: Boolean(root.near?.phoneOn)
            last: true
            icon: root.near?.paired.length > 0 ? "open_in_new" : "qr_code"
            text: root.near?.paired.length > 0 ? Tr.tr("Open the phone") : Tr.tr("Connect a phone")
            subtext: root.near?.paired.length > 0 ? Tr.tr("Notifications, files, music") : Tr.tr("With a code for its camera")
            onClicked: root.near.open("phone")
        }

        SectionHeader {
            text: Tr.tr("Send nearby")
        }

        ChoiceRow {
            first: true
            enabled: !root.near?.shut
            label: Tr.tr("Who may send to me")
            subtext: root.near?.allUntil > 0 ? Tr.tr("All until %1").arg(SettingsKit.services.clock.time(new Date(root.near.allUntil))) : Tr.tr("From phones, Windows, Mac and Linux with the free app LocalSend. You are asked each time")
            choices: root.near?.visibleChoices ?? []
            value: root.near?.visible
            onPicked: value => root.near.setVisible(value)
        }

        ToggleRow {
            text: Tr.tr("Do not ask for known devices")
            subtext: Tr.tr("Not possible yet: Muda cannot be sure who is sending")
            checked: false
            disabled: true
        }

        TextFieldRow {
            label: Tr.tr("Name of this computer")
            subtext: Tr.tr("Others see it")
            placeholderText: root.near?.hostName ?? ""
            value: root.near?.stored.name ?? ""
            maximumLength: 32
            onEditingFinished: value => {
                if (value.trim() !== (root.near.stored.name ?? ""))
                    root.near.setName(value);
            }
        }

        ToggleRow {
            text: Tr.tr("In the menu of files")
            subtext: Tr.tr("“Send to…” by right click in the file manager")
            checked: Boolean(root.near?.menu)
            onToggled: root.near.setMenu(checked)
        }

        RowButton {
            last: true
            icon: "send"
            text: Tr.tr("Send something")
            subtext: Tr.tr("Or right click on a file")
            disabled: Boolean(root.near?.shut)
            onClicked: root.near.openSend([])
        }

        SectionHeader {
            visible: (root.near?.known.length ?? 0) > 0
            text: Tr.tr("Known devices")
        }

        Repeater {
            model: root.near?.known ?? []

            ConfirmRow {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.near.known.length - 1
                icon: "devices"
                action: modelData.name
                question: Tr.tr("Press again to forget %1").arg(modelData.name)
                trailingIcon: "delete"
                onConfirmed: root.near.forget(modelData.id)
            }
        }
    }
}
