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
    readonly property var inputs: SettingsKit.services?.inputs ?? null
    readonly property var layouts: (SettingsKit.services?.layouts?.list ?? []).map(l => ({ text: l.name, value: l.layout }))
    readonly property int displayPage: SettingsKit.pageIndex("display")
    property string opened
    property string naming
    property var writing: null

    function turn(id: string): void {
        if (root.naming !== "")
            root.writing?.settle();
        root.naming = "";
        root.opened = root.opened === id ? "" : id;
    }

    function forget(run: var): void {
        root.naming = "";
        run();
    }

    component NameRow: TextFieldRow {
        id: row

        required property string of

        signal named(title: string)

        function settle(): void {
            const title = row.text.trim();
            root.naming = "";
            if (title !== "" && title !== row.value)
                row.named(title);
        }

        visible: root.naming === row.of
        label: Tr.tr("Name")
        onVisibleChanged: {
            if (!row.visible)
                return;
            row.write(row.value);
            root.writing = row;
        }
        onEditingFinished: {
            if (root.naming === row.of)
                row.settle();
        }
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

            InfoRow {
                visible: !root.known?.place
                icon: "home"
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

                        NoteText {
                            text: place.here ? Tr.tr("As it is now; what you change here is kept for this place") : Tr.tr("Can be switched on while you are there")
                        }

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

                        NameRow {
                            of: place.placeId
                            value: place.modelData.name
                            onNamed: title => root.known.changePlace(place.placeId, { name: title })
                        }

                        InfoRow {
                            actions: [
                                { text: Tr.tr("I am here now"), off: place.here, run: () => root.known.hereIs(place.placeId) },
                                { text: Tr.tr("Rename"), run: () => root.naming = place.placeId },
                                { text: Tr.tr("Forget"), run: () => root.forget(() => root.known.forgetPlace(place.placeId)) }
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
                            icon: "link"
                            label: Tr.tr("When it is connected")
                            fallbackText: Tr.tr("Ask me")
                            choices: root.known?.screenModes ?? []
                            value: display.modelData.mode
                            onPicked: value => root.known.setMode(display.key, value)
                        }

                        NameRow {
                            of: display.key
                            value: display.modelData.name
                            onNamed: title => root.known.renameScreen(display.key, title)
                        }

                        InfoRow {
                            actions: [
                                ...(display.modelData.here && root.displayPage >= 0 ? [{ text: Tr.tr("Change"), run: () => root.nState.go(root.displayPage) }] : []),
                                { text: Tr.tr("Rename"), run: () => root.naming = display.key },
                                { text: Tr.tr("Forget"), run: () => root.forget(() => root.known.forgetScreen(display.key)) }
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

                FoldRow {
                    id: sound

                    required property var modelData
                    readonly property string soundId: sound.modelData.id

                    icon: /head(set|phone)/i.test(sound.modelData.title) ? "headphones" : "volume_up"
                    text: sound.modelData.title
                    subtext: sound.modelData.volume >= 0 ? Tr.tr("Volume %1%").arg(Math.round(sound.modelData.volume * 100)) : ""
                    value: sound.modelData.now ? Tr.tr("In use") : sound.modelData.here ? Tr.tr("Connected") : ""
                    actions: [{ icon: "delete", text: Tr.tr("Forget"), run: () => root.known.forgetSound(sound.soundId) }]
                    open: root.opened === sound.soundId
                    onClicked: root.turn(sound.soundId)

                    Group {
                        first: true

                        ToggleRow {
                            icon.name: "check"
                            text: Tr.tr("Use when connected")
                            subtext: Tr.tr("Unplugged, the one before is used again")
                            checked: sound.modelData.use
                            onToggled: root.known.setUse(sound.soundId, checked)
                        }
                    }
                }
            }
        }

        Group {
            visible: (root.known?.notMice.length ?? 0) > 0 || Boolean(root.known?.padOff)
            title: Tr.tr("Touchpad & keyboard")

            ToggleRow {
                visible: Boolean(root.known?.padOff) || Boolean(root.known?.devices.some(d => d.kind === "touchpad"))
                icon.name: "touchpad"
                text: Tr.tr("Turn the touchpad off while a mouse is connected")
                checked: Boolean(root.known?.padOff)
                onToggled: root.known.setPadOff(checked)
            }

            ToggleRow {
                visible: root.inputs?.laptopKeysThere ?? false
                icon.name: "keyboard"
                text: Tr.tr("Turn the laptop's keyboard off while another one is used")
                subtext: root.inputs?.laptopKeysSays ?? ""
                checked: root.inputs?.values.laptopKeysRest ?? false
                onToggled: root.inputs.set("laptopKeysRest", checked)
            }

            Repeater {
                model: KeyedRows {
                    objectProp: "name"
                    rows: root.known?.notMice ?? []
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
                            icon.name: "mouse"
                            text: Tr.tr("Natural scrolling")
                            checked: device.facts.natural
                            onToggled: root.known.setInput(device.name, { natural: checked })
                        }

                        ChoiceRow {
                            visible: !device.facts.pointer
                            icon: "keyboard"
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
                icon: "hard_drive"
                label: Tr.tr("Save to a file")
                subtext: root.known?.failed ? "" : root.known?.message || Tr.tr("Displays, places and devices, as a file in Documents")
                actions: [
                    { text: Tr.tr("Without serials"), run: () => root.known.exportFile(true) },
                    { text: Tr.tr("Everything"), run: () => root.known.exportFile(false) }
                ]
            }

            NoteText {
                text: Tr.tr("Without serials the displays are still known again; sound and input devices stay out")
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

                    icon: "description"
                    label: file.modelData.name
                    subtext: file.modelData.path
                    actions: [{ text: Tr.tr("Add what is in it"), run: () => root.known.importFile(file.modelData.path) }]
                }
            }
        }
    }
}
