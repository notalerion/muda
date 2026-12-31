// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common
import qs.pieces

// Standard Nexus settings page for Shared Desk (docs/tasks/57-shared-desk.md).
// Uses only core Nexus controls + SettingsKit tokens so it takes the active style
// (windows, nothing, default) automatically, with drag-to-arrange computer tiles.
// The program behind it is a module of the role "shared-desk"; one at a time is on.
PageBase {
    id: root

    title: Tr.tr("Shared desk")

    readonly property var desk: SharedDesk
    readonly property bool twin: desk.twin
    readonly property var gone: root.twin && root.desk.deskEnabled ? root.desk.peers.filter(p => !p.connected) : []

    readonly property list<MenuItem> programItems: [
        MenuItem {
            text: "TwinDesk"
        },
        MenuItem {
            text: "lan-mouse"
        }
    ]

    readonly property list<string> roleValues: ["both", "give", "receive", "auto"]
    readonly property list<MenuItem> roleItems: [
        MenuItem {
            text: Tr.tr("Send and receive")
        },
        MenuItem {
            text: Tr.tr("Send only")
        },
        MenuItem {
            text: Tr.tr("Receive only")
        },
        MenuItem {
            text: Tr.tr("Automatic (send on battery)")
        }
    ]

    readonly property color accentColor: SettingsKit.active
        ? SettingsKit.colorValue("accent", Colours.palette.primary)
        : Colours.palette.primary
    readonly property color fgColor: SettingsKit.active
        ? SettingsKit.colorValue("fg", Colours.palette.onSurface)
        : Colours.palette.onSurface
    readonly property color subfgColor: SettingsKit.active
        ? SettingsKit.colorValue("subfg", Colours.palette.onSurfaceVariant)
        : Colours.palette.onSurfaceVariant
    readonly property color tileBg: SettingsKit.active
        ? SettingsKit.colorValue("cardColor", Colours.palette.surfaceContainerHigh)
        : Colours.palette.surfaceContainerHigh
    readonly property color tileBorder: SettingsKit.active
        ? SettingsKit.colorValue("cardBorderColor", Colours.palette.outlineVariant)
        : Colours.palette.outlineVariant

    function roleLabel(r: string): string {
        const idx = roleValues.indexOf(r);
        return idx >= 0 ? roleItems[idx].text : roleItems[0].text;
    }

    Component.onCompleted: root.desk.hold(true)
    Component.onDestruction: root.desk.hold(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            text: Tr.tr("Arrange computers")
            first: true
        }

        NoteText {
            text: [Tr.tr("Drag a computer to where it stands. The pointer goes over where screens touch, at the lit edges."), Tr.tr("No computer is the main one: whichever mouse you move goes over the edge to the other.")].join("\n")
        }

        ConnectedRect {
            useKitChrome: true
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: 300

            DeskMap {
                id: map

                readonly property real cardRadius: SettingsKit.active ? SettingsKit.numberValue("cardRadius", 8) : 12

                anchors.fill: parent
                computers: root.desk.computers
                ways: root.desk.ways
                movable: !root.twin || root.desk.deskEnabled
                ink: root.fgColor
                soft: root.subfgColor
                face: SettingsKit.active ? SettingsKit.colorValue("inputBg", root.tileBg) : root.tileBg
                faceLit: Qt.tint(map.face, Qt.alpha(root.fgColor, 0.08))
                line: root.tileBorder
                accent: root.accentColor
                myFace: SettingsKit.active ? root.fgColor : Colours.palette.primaryContainer
                myInk: SettingsKit.active ? SettingsKit.colorValue("ink", Colours.palette.surface) : Colours.palette.onPrimaryContainer
                radius: Math.min(12, map.cardRadius)
                family: SettingsKit.active ? SettingsKit.kit.fontFamily : Tokens.font.body.small.family
                hereText: Tr.tr("This computer")
                onText: Tr.tr("Connected")
                offText: Tr.tr("Not connected")
                onMoved: (id, x, y) => root.desk.moveComputer(id, x, y)
            }

            Text {
                visible: text !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.desk.computers.length > 0 ? parent.height - 30 : (parent.height - height) / 2
                text: root.desk.computers.length > 1 ? "" : root.twin && !root.desk.deskEnabled ? Tr.tr("Turn on shared desk to arrange your computers") : root.desk.computers.length === 1 ? Tr.tr("No other computers yet") : root.desk.old ? "" : Tr.tr("Waiting for TwinDesk")
                color: root.subfgColor
                font.family: map.family
                font.pixelSize: 13
            }
        }

        Repeater {
            model: root.gone

            ConfirmRow {
                id: goneRow

                required property var modelData

                first: true
                last: true
                Layout.topMargin: Tokens.spacing.small
                action: Tr.tr("Remove %1").arg(goneRow.modelData.label)
                question: Tr.tr("Press again to remove %1").arg(goneRow.modelData.label)
                subtext: Tr.tr("Not connected. To use it here again, both computers have to be connected anew")
                disabled: root.desk.busy
                onConfirmed: root.desk.removeComputer(goneRow.modelData.fingerprint)
            }
        }

        RowButton {
            visible: root.twin && (!root.desk.built || root.desk.old || root.desk.building)
            first: true
            last: true
            Layout.topMargin: Tokens.spacing.small
            icon: "build"
            text: root.desk.building ? Tr.tr("Building TwinDesk. Click to cancel") : root.desk.old ? Tr.tr("Build TwinDesk again") : Tr.tr("Build TwinDesk")
            subtext: root.desk.building ? root.desk.buildStep : root.desk.old ? Tr.tr("Needed once: until then your computers cannot be arranged here") : Tr.tr("It is not built yet: downloads about 118 MB from github.com and npmjs.org, compiles it and turns the shared desk on")
            onClicked: root.desk.building ? root.desk.stopBuild() : root.desk.build()
        }

        RowButton {
            visible: root.twin && root.desk.deskEnabled && !root.desk.access
            first: true
            last: true
            Layout.topMargin: Tokens.spacing.small
            icon: "keyboard"
            text: Tr.tr("Allow mouse and keyboard")
            subtext: Tr.tr("Asks for your password. Only the helper of TwinDesk gets this right, not your whole account")
            disabled: root.desk.busy
            onClicked: root.desk.giveAccess()
        }

        RowButton {
            visible: root.twin && !root.desk.deskEnabled && root.desk.built && root.desk.given
            first: true
            last: true
            Layout.topMargin: Tokens.spacing.small
            icon: "keyboard"
            text: Tr.tr("Take back mouse and keyboard")
            subtext: Tr.tr("The helper of TwinDesk may still read all keys, though the shared desk is off. Asks for your password")
            disabled: root.desk.busy
            onClicked: root.desk.takeAccess()
        }

        RowButton {
            visible: root.twin && root.desk.deskEnabled && root.desk.canOpenWall
            first: true
            last: true
            Layout.topMargin: Tokens.spacing.small
            icon: "shield"
            text: Tr.tr("Let your computers in")
            subtext: root.desk.wallText
            disabled: root.desk.busy
            onClicked: root.desk.fitWall()
        }

        Text {
            visible: root.twin && root.desk.deskEnabled && root.desk.wallText !== "" && !root.desk.canOpenWall
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            text: root.desk.wallText
            color: root.subfgColor
            wrapMode: Text.Wrap
            font.pixelSize: 13
        }

        // What TwinDesk does not let others do from outside happens in its own window
        RowButton {
            visible: root.twin
            first: true
            last: true
            Layout.topMargin: Tokens.spacing.small
            icon: "add_link"
            text: Tr.tr("Pair a computer or a phone")
            subtext: root.desk.deskEnabled ? Tr.tr("Opens TwinDesk; both sides show the same number") : Tr.tr("Turn the shared desk on first")
            trailingIcon: "open_in_new"
            disabled: !root.desk.deskEnabled
            onClicked: root.desk.openWindow()
        }

        SectionHeader {
            text: Tr.tr("Sharing switches")
        }

        SelectRow {
            first: true
            visible: root.desk.installed.length > 1
            label: Tr.tr("Program")
            subtext: Tr.tr("Every computer needs the same one")
            menuItems: root.programItems
            active: root.programItems[root.desk.programs.findIndex(p => p.module === root.desk.module)]
            onSelected: item => root.desk.setProgram(root.desk.programs[root.programItems.indexOf(item)].module)
        }

        ToggleRow {
            first: root.desk.installed.length < 2
            disabled: root.twin && !root.desk.built
            text: Tr.tr("Enable shared desk")
            subtext: root.desk.statusMessage || Tr.tr("Share with paired computers on this network")
            checked: root.desk.deskEnabled
            onToggled: root.desk.setDeskEnabled(checked)
        }

        ToggleRow {
            text: Tr.tr("Share pointer and keyboard")
            subtext: Tr.tr("Move the pointer over the edge of the screen to the next computer")
            checked: root.desk.pointerEnabled
            onToggled: root.desk.setSetting("pointer", checked)
        }

        ToggleRow {
            text: Tr.tr("Share clipboard")
            subtext: Tr.tr("Encrypted text and images; password-manager entries are skipped")
            checked: root.desk.clipboardEnabled
            onToggled: root.desk.setSetting("clipboard", checked)
        }

        ToggleRow {
            last: !root.twin
            text: root.twin ? Tr.tr("Share files") : Tr.tr("Share copied files")
            subtext: root.twin ? Tr.tr("Drag a file against the edge and keep pushing, or copy it with Ctrl+Alt+C and paste it there with Ctrl+Alt+V. It lands in the open folder or on the desktop under the pointer, else in Downloads; a folder inside a window cannot be aimed at. Nothing is replaced or opened") : Tr.tr("Off by default; every copied file is sent at once (max 20 files within the total limit), saved in one folder, never overwritten or opened")
            checked: root.desk.filesEnabled
            onToggled: root.desk.setSetting("files", checked)
        }

        ToggleRow {
            visible: root.twin
            last: true
            text: Tr.tr("Phone")
            subtext: Tr.tr("Lets a phone with the TwinDesk app join, also over Bluetooth. Computers you paired can then see and use a phone that is connected here")
            checked: root.desk.phoneEnabled
            onToggled: root.desk.setSetting("phone", checked)
        }

        SectionHeader {
            visible: !root.twin
            text: Tr.tr("Limits and pairing")
        }

        SelectRow {
            visible: !root.twin
            first: true
            label: Tr.tr("Direction")
            subtext: Tr.tr("Control whether this computer sends, receives, or both")
            menuItems: root.roleItems
            active: root.roleItems[Math.max(0, root.roleValues.indexOf(root.desk.role))]
            onSelected: item => {
                const idx = root.roleItems.indexOf(item);
                if (idx >= 0)
                    root.desk.setSetting("role", root.roleValues[idx]);
            }
        }

        StepperRow {
            visible: !root.twin
            label: Tr.tr("Clipboard size limit (MB)")
            subtext: Tr.tr("Copies larger than this limit are never sent")
            value: root.desk.clipboardMaxMb
            from: 1
            to: 50
            stepSize: 1
            onMoved: v => root.desk.setSetting("clipboard_max_mb", Math.round(v))
        }

        StepperRow {
            visible: !root.twin
            label: Tr.tr("File size limit (MB)")
            subtext: Tr.tr("Maximum total size per copied batch; larger files are refused")
            value: root.desk.fileMaxMb
            from: 1
            to: 100
            stepSize: 5
            onMoved: v => root.desk.setSetting("file_max_mb", Math.round(v))
        }

        InfoRow {
            visible: !root.twin
            label: Tr.tr("Received files folder")
            value: root.desk.fileReceiveDir !== "" ? root.desk.fileReceiveDir : Tr.tr("~/Downloads/SharedDesk")
        }

        InfoRow {
            visible: !root.twin
            last: true
            label: Tr.tr("Certificate fingerprint")
            value: root.desk.localFingerprint !== "" ? root.desk.localFingerprint.slice(0, 23) + "..." : Tr.tr("Not generated yet")
        }
    }
}
