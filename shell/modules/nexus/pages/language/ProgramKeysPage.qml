// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at pages/hardware/SpecialKeysPage.qml, whose way of hearing a key this is
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var keys: SettingsKit.services.shortcuts
    readonly property var apps: SettingsKit.services.apps
    readonly property string wished: root.keys.wished
    readonly property var given: root.keys.programs
    readonly property var choices: SettingsKit.services.deviceKeys.installed.filter(e => e?.id && e.name && !e.noDisplay).map(e => ({ text: root.nameOf(String(e.id)), value: String(e.id) })).sort((a, b) => a.text.localeCompare(b.text))
    property string program: ""
    readonly property string entry: root.keys.programMark + root.program
    readonly property bool waits: root.program !== "" && root.keys.waiting === root.entry

    title: Tr.tr("Keys for programs")
    isSubPage: true

    function begin(program: string): void {
        root.program = program;
        root.keys.wait(root.entry);
    }

    function takeWish(): void {
        if (root.wished === "")
            return;
        const program = root.wished;
        root.keys.wished = "";
        root.begin(program);
    }

    function nameOf(program: string): string {
        return root.apps.isGone(program) ? root.given[program]?.name ?? "" : root.apps.identity(program).name;
    }

    onWishedChanged: Qt.callLater(root.takeWish)
    onGivenChanged: root.program = ""
    onWaitsChanged: {
        if (root.waits)
            ear.forceActiveFocus();
    }
    Component.onCompleted: {
        root.keys.refresh();
        root.takeWish();
    }
    Component.onDestruction: {
        if (root.waits)
            root.keys.wait("");
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Item {
            id: ear

            onActiveFocusChanged: {
                if (!ear.activeFocus && root.waits)
                    Qt.callLater(ear.forceActiveFocus);
            }
            Keys.onShortcutOverride: event => event.accepted = root.waits
            Keys.onPressed: event => {
                event.accepted = root.waits;
                if (root.waits)
                    root.keys.pressed(event);
            }
        }

        Group {
            first: true

            PickRow {
                page: root
                icon: "apps"
                label: Tr.tr("A key for a program")
                fallbackText: Tr.tr("Choose a program")
                choices: root.choices
                value: root.program
                onPicked: value => root.begin(value)
            }

            RowButton {
                visible: root.program !== ""
                icon: root.waits ? "hourglass_top" : "keyboard_command_key"
                text: root.waits ? root.keys.asks : Tr.tr("Press a key for %1").arg(root.nameOf(root.program))
                subtext: !root.waits ? "" : root.keys.wantedNote || Tr.tr("Escape to stop")
                onClicked: root.waits ? root.keys.wait("") : root.begin(root.program)
            }
        }

        Group {
            visible: Object.keys(root.given).length > 0
            title: Tr.tr("Your keys")

            Repeater {
                model: Object.keys(root.given)

                InfoRow {
                    id: row

                    required property string modelData
                    readonly property var about: root.given[row.modelData] ?? null
                    readonly property string twin: root.keys.list.find(e => e.id === root.keys.programMark + row.modelData)?.twin ?? ""

                    label: root.nameOf(row.modelData)
                    subtext: root.apps.isGone(row.modelData) ? Tr.tr("It is not there any more") : root.keys.noteOf(row.twin)
                    value: root.keys.parts(row.about?.key ?? "").join(" + ")
                    actions: [
                        { text: Tr.tr("Change"), off: root.apps.isGone(row.modelData), run: () => root.begin(row.modelData) },
                        { text: Tr.tr("Remove"), run: () => root.keys.setProgram(row.modelData, null) }
                    ]
                }
            }
        }

        Group {
            RowButton {
                icon: "keyboard"
                text: Tr.tr("All shortcuts")
                trailingIcon: "open_in_new"
                onClicked: root.keys.show()
            }
        }
    }
}
