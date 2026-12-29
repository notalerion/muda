// SPDX-License-Identifier: GPL-3.0-or-later
// Known screens, places and devices, in Caelestia's own look
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var known: SettingsKit.services?.known ?? null
    readonly property var place: root.known?.place ?? null
    property string opened: ""

    title: Tr.tr("Known screens and places")
    isSubPage: true

    Component.onCompleted: {
        root.known?.readDevices();
        root.known?.findFiles();
        SettingsKit.services?.printers?.refresh();
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            first: true
            text: root.place ? Tr.tr("You are here: %1").arg(root.place.name) : Tr.tr("Places")
        }

        // Not known yet: one press gives it a name
        Repeater {
            model: root.known?.canAddPlace ? [[Tr.tr("Home"), "home"], [Tr.tr("School"), "school"], [Tr.tr("Work"), "work"], [Tr.tr("Another place"), "other"]] : []

            RowButton {
                required property var modelData
                required property int index

                first: index === 0
                icon: modelData[1] === "other" ? "location_on" : modelData[1]
                text: modelData[0]
                subtext: Tr.tr("Remember this place by its displays, dock or network")
                onClicked: root.known.addPlace(modelData[0], modelData[1])
            }
        }
        Repeater {
            model: root.place ? root.known.placeParts : []

            ToggleRow {
                required property var modelData
                required property int index

                first: index === 0
                text: modelData.title
                subtext: root.known.valueText(modelData.key, root.known.now[modelData.key])
                checked: modelData.key in (root.place?.set ?? {})
                onToggled: root.known.setPart(root.place.id, modelData.key, checked)
            }
        }
        Repeater {
            model: root.known?.places ?? []

            RowButton {
                required property var modelData

                icon: "delete"
                text: Tr.tr("Forget %1").arg(modelData.name)
                subtext: root.known.marks(modelData)
                onClicked: root.known.forgetPlace(modelData.id)
            }
        }

        SectionHeader {
            text: Tr.tr("Displays")
        }
        Repeater {
            model: root.known?.screens ?? []

            ColumnLayout {
                id: display

                required property var modelData
                required property int index
                readonly property string key: display.modelData.key

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                RowButton {
                    first: display.index === 0
                    icon: display.modelData.kind === "tv" ? "tv" : display.modelData.kind === "panel" ? "laptop" : "monitor"
                    text: display.modelData.name
                    subtext: [display.modelData.here ? Tr.tr("Connected") : "", ...display.modelData.facts].filter(Boolean).join(", ")
                    trailingIcon: root.opened === display.key ? "expand_less" : "expand_more"
                    onClicked: root.opened = root.opened === display.key ? "" : display.key
                }
                RowButton {
                    visible: root.opened === display.key
                    icon: "delete"
                    text: Tr.tr("Forget")
                    onClicked: root.known.forgetScreen(display.key)
                }
            }
        }

        SectionHeader {
            visible: (root.known?.sounds.length ?? 0) > 0
            text: Tr.tr("Sound: use when connected")
        }
        Repeater {
            model: root.known?.sounds ?? []

            ToggleRow {
                required property var modelData
                required property int index

                first: index === 0
                text: modelData.title
                subtext: modelData.volume >= 0 ? Tr.tr("Volume %1%").arg(Math.round(modelData.volume * 100)) : ""
                checked: modelData.use
                onToggled: root.known.setUse(modelData.id, checked)
            }
        }

        SectionHeader {
            visible: pad.visible
            text: Tr.tr("Mouse and touchpad")
        }
        ToggleRow {
            id: pad

            first: true
            last: true
            visible: Boolean(root.known?.padOff) || Boolean(root.known?.devices.some(d => d.kind === "touchpad"))
            text: Tr.tr("Turn the touchpad off while a mouse is connected")
            checked: Boolean(root.known?.padOff)
            onToggled: root.known.setPadOff(checked)
        }

        SectionHeader {
            text: Tr.tr("For another computer")
        }
        RowButton {
            first: true
            icon: "save"
            text: Tr.tr("Save to a file, without serial numbers")
            subtext: root.known?.message || Tr.tr("In Documents")
            onClicked: root.known?.exportFile(true)
        }
        RowButton {
            last: (root.known?.files.length ?? 0) === 0
            icon: "save"
            text: Tr.tr("Save everything to a file")
            onClicked: root.known?.exportFile(false)
        }
        Repeater {
            model: root.known?.files ?? []

            RowButton {
                required property var modelData

                icon: "upload_file"
                text: Tr.tr("Add what is in %1").arg(modelData.name)
                subtext: modelData.path
                onClicked: root.known.importFile(modelData.path)
            }
        }
    }
}
