// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

// Each app: opens with a click, its way below
PageBase {
    id: root

    readonly property var security: SettingsKit.services?.security ?? null
    property string name: ""

    title: Tr.tr("Apps")
    isSubPage: true
    Component.onCompleted: root.security?.refresh()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: Tr.tr("Opened from here an app goes its way. Opened as usual it goes out directly.")
        }

        NoteText {
            bad: true
            text: root.security?.error ?? ""
        }

        Repeater {
            model: root.security?.apps ?? []

            ColumnLayout {
                id: app

                required property var modelData

                Layout.fillWidth: true
                Layout.bottomMargin: Tokens.spacing.small
                spacing: Tokens.spacing.extraSmall / 2

                RowButton {
                    first: true
                    last: app.modelData.kind === "web"
                    icon: ({ browser: "public", mail: "mail", chat: "chat", web: "chat", files: "download" })[app.modelData.kind] ?? "apps"
                    text: app.modelData.name
                    subtext: root.security.wayOf(app.modelData)
                    trailingIcon: app.modelData.running ? "close" : "open_in_new"
                    disabled: !app.modelData.running && (app.modelData.blocked || app.modelData.lacks)
                    onClicked: app.modelData.running ? root.security.closeApp(app.modelData.id) : root.security.open(app.modelData.id)
                }

                ChoiceRow {
                    visible: app.modelData.kind !== "web"
                    last: !camera.visible && !gone.visible
                    label: Tr.tr("In Normal")
                    choices: root.security.appChoices
                    value: app.modelData.tunnel || "-"
                    fallbackText: app.modelData.tunnel
                    onPicked: value => root.security.setApp(app.modelData.id, "tunnel", value)
                }

                ToggleRow {
                    id: camera

                    visible: app.modelData.isolated && app.modelData.kind === "chat"
                    last: true
                    text: Tr.tr("May use the camera")
                    checked: app.modelData.camera
                    onToggled: root.security.setApp(app.modelData.id, "camera", checked)
                }

                ConfirmRow {
                    id: gone

                    visible: app.modelData.own
                    last: true
                    icon: "delete"
                    action: Tr.tr("Take it out of the list")
                    question: Tr.tr("Press again")
                    subtext: Tr.tr("Its folder stays")
                    onConfirmed: root.security.forgetApp(app.modelData.id)
                }
            }
        }

        SectionHeader {
            text: Tr.tr("A new one")
        }

        TextFieldRow {
            first: true
            label: Tr.tr("Name")
            maximumLength: 10
            onValueEdited: value => root.name = value
        }

        RowButton {
            icon: "mail"
            text: Tr.tr("Mail account")
            subtext: Tr.tr("A browser of its own and the tunnel mail-NAME, so that nobody connects two accounts")
            disabled: root.name === ""
            onClicked: root.security.addApp("mail", root.name)
        }

        RowButton {
            last: true
            icon: "public"
            text: Tr.tr("Browser")
            subtext: Tr.tr("Its own sign-ins and history")
            disabled: root.name === ""
            onClicked: root.security.addApp("browser", root.name)
        }

        SectionHeader {
            text: Tr.tr("For all")
        }

        ToggleRow {
            first: true
            text: Tr.tr("Show them in the launcher")
            subtext: Tr.tr("With “(Security)” after the name")
            checked: Boolean(root.security?.state.menu)
            onToggled: root.security.setOption("menu", checked)
        }

        ToggleRow {
            text: Tr.tr("Links open in the browser of the app they come from")
            subtext: Tr.tr("Becomes your default browser; the one of now comes back when you switch this off")
            checked: Boolean(root.security?.state.links)
            onToggled: root.security.setOption("links", checked)
        }

        ToggleRow {
            last: true
            text: Tr.tr("Mail may go out directly in Unprotected")
            subtext: Tr.tr("Your providers then see your own address")
            checked: Boolean(root.security?.state.mailDirect)
            onToggled: root.security.setOption("mailDirect", checked)
        }

        SectionHeader {
            text: Tr.tr("While you share the screen")
        }

        TextFieldRow {
            first: true
            last: true
            label: Tr.tr("These windows are black for the others")
            subtext: Tr.tr("Classes of windows, with commas between")
            value: (root.security?.sharing ?? []).join(", ")
            onEditingFinished: value => root.security.setOption("sharing", value.split(",").map(x => x.trim()).filter(Boolean))
        }
    }
}
