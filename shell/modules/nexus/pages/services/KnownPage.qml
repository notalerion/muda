// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.pieces
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var known: SettingsKit.services?.known ?? null
    readonly property var layouts: (SettingsKit.services?.layouts?.list ?? []).map(l => ({ text: l.name, value: l.layout }))
    property string opened
    property string naming

    function turn(id: string): void {
        root.naming = "";
        root.opened = root.opened === id ? "" : id;
    }

    function rename(name: string, take: var): void {
        root.naming = "";
        if (name.trim() !== "")
            take(name.trim());
    }

    title: Tr.tr("Known screens and places")
    isSubPage: true
    Component.onCompleted: {
        root.known?.readDevices();
        root.known?.findFiles();
        SettingsKit.services?.printers?.refresh();
        root.opened = root.known?.placeId ?? "";
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true
            title: Tr.tr("Places")

            InfoRow {
                visible: !root.known?.place
                label: Tr.tr("This place is not known")
                subtext: root.known?.canAddPlace ? Tr.tr("Known again by its displays, dock or network") : Tr.tr("Connect a display, a dock or a network to know a place again")
                actions: root.known?.canAddPlace ? root.known.placeKinds.map(k => ({ text: k.text, run: () => root.known.addPlace(k.text, k.value) })) : []
            }

            Repeater {
                model: KeyedRows {
                    objectProp: "id"
                    rows: root.known?.places ?? []
                }

                FoldRow {
                    id: place

                    required property var modelData
                    readonly property string placeId: place.modelData.id
                    readonly property bool here: place.placeId === root.known.placeId

                    icon: ["home", "school", "work"].includes(place.modelData.kind) ? place.modelData.kind : "location_on"
                    text: place.modelData.name
                    subtext: root.known.marks(place.modelData)
                    value: place.here ? Tr.tr("You are here") : ""
                    open: root.opened === place.placeId
                    onClicked: root.turn(place.placeId)

                    Group {
                        first: true

                        Repeater {
                            model: root.known.placeParts

                            ToggleRow {
                                id: part

                                required property var modelData
                                readonly property bool kept: part.modelData.key in (place.modelData.set ?? {})

                                disabled: !place.here && !part.kept
                                text: part.modelData.title
                                subtext: root.known.valueText(part.modelData.key, part.kept ? place.modelData.set[part.modelData.key] : place.here ? root.known.now[part.modelData.key] : "")
                                checked: part.kept
                                onToggled: root.known.setPart(place.placeId, part.modelData.key, checked)
                            }
                        }

                        TextFieldRow {
                            visible: root.naming === place.placeId
                            label: Tr.tr("Name")
                            value: place.modelData.name
                            onAccepted: name => root.rename(name, title => root.known.changePlace(place.placeId, { name: title }))
                        }

                        InfoRow {
                            actions: [
                                { text: Tr.tr("I am here now"), off: place.here, run: () => root.known.hereIs(place.placeId) },
                                { text: Tr.tr("Rename"), run: () => root.naming = place.placeId },
                                { text: Tr.tr("Forget"), run: () => root.known.forgetPlace(place.placeId) }
                            ]
                        }
                    }
                }
            }
        }

        Group {
            visible: (root.known?.screens.length ?? 0) > 0
            title: Tr.tr("Displays")

            Repeater {
                model: KeyedRows {
                    objectProp: "key"
                    rows: root.known?.screens ?? []
                }

                FoldRow {
                    id: display

                    required property var modelData
                    readonly property string key: display.modelData.key

                    icon: ({ tv: "tv", panel: "laptop" })[display.modelData.kind] ?? "monitor"
                    text: display.modelData.name
                    subtext: display.modelData.facts.join("  ·  ")
                    value: display.modelData.here ? Tr.tr("Connected") : ""
                    open: root.opened === display.key
                    onClicked: root.turn(display.key)

                    Group {
                        first: true

                        ChoiceRow {
                            visible: display.modelData.kind !== "panel"
                            label: Tr.tr("When it is connected")
                            fallbackText: Tr.tr("Ask me")
                            choices: root.known?.screenModes ?? []
                            value: display.modelData.mode
                            onPicked: value => root.known.setMode(display.key, value)
                        }

                        TextFieldRow {
                            visible: root.naming === display.key
                            label: Tr.tr("Name")
                            value: display.modelData.name
                            onAccepted: name => root.rename(name, title => root.known.renameScreen(display.key, title))
                        }

                        InfoRow {
                            actions: [
                                { text: Tr.tr("Rename"), run: () => root.naming = display.key },
                                { text: Tr.tr("Forget"), run: () => root.known.forgetScreen(display.key) }
                            ]
                        }
                    }
                }
            }
        }

        Group {
            visible: (root.known?.sounds.length ?? 0) > 0
            title: Tr.tr("Sound devices")

            Repeater {
                model: KeyedRows {
                    objectProp: "id"
                    rows: root.known?.sounds ?? []
                }

                ToggleRow {
                    required property var modelData

                    text: modelData.title
                    subtext: [Tr.tr("Use when connected"), modelData.volume >= 0 ? Tr.tr("Volume %1%").arg(Math.round(modelData.volume * 100)) : ""].filter(Boolean).join("  ·  ")
                    checked: modelData.use
                    onToggled: root.known.setUse(modelData.id, checked)
                }
            }
        }

        Group {
            visible: (root.known?.devices.length ?? 0) > 0 || Boolean(root.known?.padOff)
            title: Tr.tr("Mouse & keyboard")

            ToggleRow {
                visible: Boolean(root.known?.padOff) || Boolean(root.known?.devices.some(d => d.kind === "touchpad"))
                text: Tr.tr("Turn the touchpad off while a mouse is connected")
                checked: Boolean(root.known?.padOff)
                onToggled: root.known.setPadOff(checked)
            }

            Repeater {
                model: KeyedRows {
                    objectProp: "name"
                    rows: root.known?.devices ?? []
                }

                FoldRow {
                    id: device

                    required property var modelData
                    readonly property string name: device.modelData.name
                    readonly property var facts: root.known.inputFacts(device.modelData)

                    icon: device.facts.pointer ? "mouse" : "keyboard"
                    text: device.modelData.title
                    subtext: device.facts.differs ? Tr.tr("Has its own settings") : Tr.tr("Like all others")
                    actions: device.facts.differs ? [{ icon: "undo", text: Tr.tr("Like all others"), run: () => root.known.forgetInput(device.name) }] : []
                    open: root.opened === device.name
                    onClicked: root.turn(device.name)

                    Group {
                        first: true

                        SliderRow {
                            visible: device.facts.pointer
                            icon: "speed"
                            label: Tr.tr("Pointer speed")
                            valueLabel: String(Math.round(device.facts.speed * 10))
                            value: (device.facts.speed + 1) / 2
                            onMoved: value => root.known.setInput(device.name, { speed: Math.round(value * 20 - 10) / 10 })
                        }

                        ToggleRow {
                            visible: device.facts.pointer
                            text: Tr.tr("Natural scrolling")
                            checked: device.facts.natural
                            onToggled: root.known.setInput(device.name, { natural: checked })
                        }

                        ChoiceRow {
                            visible: !device.facts.pointer
                            label: Tr.tr("Keyboard layout")
                            fallbackText: Tr.tr("Like all others")
                            choices: root.layouts
                            value: device.facts.own.layout ?? null
                            onPicked: value => root.known.setInput(device.name, { layout: value })
                        }
                    }
                }
            }
        }

        Group {
            title: Tr.tr("For another computer")

            InfoRow {
                label: Tr.tr("Save to a file")
                subtext: root.known?.failed ? "" : root.known?.message || Tr.tr("Displays, places and devices, as a file in Documents")
                actions: [
                    { text: Tr.tr("Without serials"), run: () => root.known.exportFile(true) },
                    { text: Tr.tr("Everything"), run: () => root.known.exportFile(false) }
                ]
            }

            NoteText {
                bad: true
                text: root.known?.failed ? root.known.message : ""
            }

            Repeater {
                model: root.known?.files ?? []

                InfoRow {
                    id: file

                    required property var modelData

                    label: file.modelData.name
                    subtext: file.modelData.path
                    actions: [{ text: Tr.tr("Add what is in it"), run: () => root.known.importFile(file.modelData.path) }]
                }
            }
        }
    }
}
