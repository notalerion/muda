// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var privacy: SettingsKit.services?.privacy ?? null
    readonly property string kind: root.privacy?.opened ?? "camera"
    readonly property bool screen: root.kind === "screen"
    readonly property bool portal: root.privacy?.access.portal !== false
    readonly property var asked: root.privacy?.access[root.kind] ?? []
    readonly property var users: root.privacy?.users(root.kind) ?? []

    readonly property string sign: ({ camera: "photo_camera", microphone: "mic", screen: "screen_share" })[root.kind]

    function picture(app: string, binary: string): string {
        return SettingsKit.services?.apps?.iconForAny([app, binary, app.toLowerCase()]) ?? "";
    }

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

        Group {
            first: true
            visible: !root.screen

            ToggleRow {
                disabled: !root.portal
                icon.name: root.sign
                text: root.kind === "camera" ? Tr.tr("Apps may use the camera") : Tr.tr("Apps may use the microphone")
                subtext: Tr.tr("Those that ask the system for it, such as Flatpak apps")
                checked: !root.privacy?.access.off[root.kind]
                onToggled: root.privacy.setOff(root.kind, !checked)
            }
        }

        Group {
            title: root.screen ? Tr.tr("May share the screen without asking") : Tr.tr("Apps that asked")

            NoteText {
                text: root.asked.length > 0 ? "" : root.portal ? Tr.tr("No app has asked yet") : Tr.tr("The permission service (xdg-desktop-portal) does not run")
            }

            Repeater {
                model: root.screen ? [] : root.asked

                ToggleRow {
                    required property var modelData

                    picture: root.picture(modelData.app, "")
                    text: root.appName(modelData.app)
                    checked: Boolean(modelData.allow)
                    onToggled: root.privacy.setAllowed(root.kind, modelData.app, checked)
                }
            }

            Repeater {
                model: root.screen ? root.asked : []

                InfoRow {
                    id: viewer

                    required property var modelData

                    icon: root.sign
                    picture: root.picture(viewer.modelData.app, "")
                    label: root.appName(viewer.modelData.app)
                    actions: [{ text: Tr.tr("Ask again"), run: () => root.privacy.forgetScreen(viewer.modelData.app) }]
                }
            }
        }

        NoteText {
            bad: true
            text: root.privacy?.error ?? ""
        }

        Group {
            title: Tr.tr("Used by")

            NoteText {
                text: root.users.length > 0 ? "" : Tr.tr("No app has used it")
            }

            Repeater {
                model: root.users

                InfoRow {
                    id: user

                    required property var modelData

                    icon: root.sign
                    picture: root.picture(modelData.app, modelData.binary)
                    label: root.appName(modelData.app)
                    actions: modelData.stops ? [{ text: Tr.tr("Stop it now"), run: () => SettingsKit.services.security.cut(root.kind, user.modelData.stops) }] : []
                    value: modelData.now ? Tr.tr("In use now") : new Date(modelData.last).toLocaleString(Tr.locale, Locale.ShortFormat)
                }
            }

            RowButton {
                visible: root.users.some(u => !u.now)
                icon: "delete"
                text: Tr.tr("Clear this list")
                subtext: Tr.tr("For camera, microphone and screen")
                onClicked: root.privacy.clearHistory()
            }
        }

        NoteText {
            text: root.kind === "camera" ? Tr.tr("Apps installed in the usual way do not ask. Those that open the camera directly are seen only while this page is open.") : Tr.tr("Apps installed in the usual way do not ask; they are listed here when they record.")
        }
    }
}
