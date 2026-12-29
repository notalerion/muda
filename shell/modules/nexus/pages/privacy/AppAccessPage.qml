// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

// Camera, microphone or screen: who may use it, who does, who did
PageBase {
    id: root

    readonly property var privacy: SettingsKit.services?.privacy ?? null
    readonly property string kind: root.privacy?.opened ?? "camera"
    readonly property var asked: root.privacy?.access[root.kind] ?? []
    readonly property var users: root.privacy?.users(root.kind) ?? []

    function appName(app: string): string {
        return app === "" ? Tr.tr("Apps without a name") : SettingsData.desktopEntry(app)?.name || app;
    }

    title: ({ camera: Tr.tr("Camera"), microphone: Tr.tr("Microphone"), screen: Tr.tr("Screen") })[root.kind]
    isSubPage: true
    Component.onCompleted: root.privacy?.loadAccess()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        ToggleRow {
            visible: root.kind !== "screen"
            first: true
            last: true
            text: root.kind === "camera" ? Tr.tr("Apps may use the camera") : Tr.tr("Apps may use the microphone")
            subtext: Tr.tr("Those that ask the system for it, such as Flatpak apps")
            checked: !root.privacy?.access.off[root.kind]
            onToggled: root.privacy.setOff(root.kind, !checked)
        }

        SectionHeader {
            text: root.kind === "screen" ? Tr.tr("May share the screen without asking") : Tr.tr("Apps that asked")
        }

        InfoRow {
            visible: root.asked.length === 0
            first: true
            last: true
            label: root.privacy?.access.portal === false ? Tr.tr("The permission service (xdg-desktop-portal) does not run") : Tr.tr("No app has asked yet")
            value: ""
        }

        Repeater {
            model: root.kind === "screen" ? [] : root.asked

            ToggleRow {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.asked.length - 1
                text: root.appName(modelData.app)
                checked: Boolean(modelData.allow)
                onToggled: root.privacy.setAllowed(root.kind, modelData.app, checked)
            }
        }

        Repeater {
            model: root.kind === "screen" ? root.asked : []

            RowButton {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.asked.length - 1
                icon: "screen_share"
                text: root.appName(modelData.app)
                subtext: Tr.tr("Click to have it ask again")
                trailingIcon: "delete"
                onClicked: root.privacy.forgetScreen(modelData.app)
            }
        }

        NoteText {
            bad: true
            text: root.privacy?.error ?? ""
        }

        SectionHeader {
            text: Tr.tr("Used by")
        }

        InfoRow {
            visible: root.users.length === 0
            first: true
            last: true
            label: Tr.tr("No app has used it")
            value: ""
        }

        Repeater {
            model: root.users

            InfoRow {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.users.length - 1 && !clear.visible
                label: root.appName(modelData.app)
                value: modelData.now ? Tr.tr("In use now") : new Date(modelData.last).toLocaleString(Tr.locale, Locale.ShortFormat)
            }
        }

        RowButton {
            id: clear

            visible: root.users.some(u => !u.now)
            last: true
            icon: "delete"
            text: Tr.tr("Clear this list")
            subtext: Tr.tr("For camera, microphone and screen")
            onClicked: root.privacy.clearHistory()
        }

        NoteText {
            text: root.kind === "camera" ? Tr.tr("Apps installed in the usual way do not ask. Those that open the camera directly are seen only while this page is open.") : Tr.tr("Apps installed in the usual way do not ask; they are listed here when they record.")
        }
    }
}
