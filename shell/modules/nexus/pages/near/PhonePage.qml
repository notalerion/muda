// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common
import qs.pieces

// One phone: a switch for each thing it may do
PageBase {
    id: root

    readonly property var near: SettingsKit.services?.near ?? null
    readonly property var phone: root.near?.devices.find(d => d.id === root.nState.nearDevice) ?? null
    readonly property var rows: (root.near?.permissions ?? []).filter(p => root.phone?.allowed[p.key] !== undefined)

    title: root.phone?.name ?? Tr.tr("Phone")
    isSubPage: true
    Component.onCompleted: root.near?.hold(true)
    Component.onDestruction: root.near?.hold(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: root.phone ? root.near.lineOf(root.phone) : ""
        }

        NoteText {
            bad: true
            text: root.near?.error ?? ""
        }

        RowButton {
            first: true
            icon: "notifications_active"
            text: Tr.tr("Let it ring")
            disabled: !root.phone?.here || !root.phone.allowed.findmyphone
            onClicked: root.near.ring(root.phone.id)
        }

        RowButton {
            last: true
            icon: "open_in_new"
            text: Tr.tr("Open the phone")
            onClicked: root.near.open("phone")
        }

        SectionHeader {
            text: Tr.tr("What it may do")
        }

        Repeater {
            model: KeyedRows {
                objectProp: "key"
                rows: root.rows
            }

            ToggleRow {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.rows.length - 1
                text: modelData.title
                subtext: modelData.sub
                checked: Boolean(root.phone?.allowed[modelData.key])
                onToggled: root.near.allow(root.phone.id, modelData.key, checked)
            }
        }

        NoteText {
            visible: Boolean(root.near?.lacks.includes("sshfs"))
            text: Tr.tr("Photos and storage need %1, which is not installed.").arg("sshfs")
        }

        ConfirmRow {
            Layout.topMargin: Tokens.spacing.large
            first: true
            last: true
            icon: "link_off"
            action: Tr.tr("Disconnect this phone")
            question: Tr.tr("Press again: it has to be connected anew afterwards")
            onConfirmed: root.near.unpair(root.phone.id)
        }
    }
}
