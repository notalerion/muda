// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.pieces
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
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
    Component.onCompleted: {
        root.known?.readDevices();
        root.known?.findFiles();
        SettingsKit.services?.printers?.refresh();
        root.opened = root.known?.placeId ?? "";
    }

    Group {
        first: true

        RowTable {
            table: [
                {
                    icon: "home", text: Tr.tr("This place is not known"),
                    about: () => root.known?.canAddPlace ? Tr.tr("Known again by its displays, dock or network") : Tr.tr("Connect a display, a dock or a network to know a place again"),
                    shown: () => !root.known?.place,
                    actions: () => root.known?.canAddPlace ? root.known.placeKinds.map(k => ({ text: k.text, run: () => root.known.addPlace(k.text, k.value) })) : []
                }
            ]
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

                    RowTable {
                        table: [
                            { note: () => place.here ? Tr.tr("As it is now; what you change here is kept for this place") : Tr.tr("Can be switched on while you are there") },
                            {
                                each: () => root.known.placeParts,
                                row: part => {
                                    const kept = part.key in (place.modelData.set ?? {});
                                    return {
                                        text: part.title, about: root.known.valueText(part.key, kept ? place.modelData.set[part.key] : place.here ? root.known.now[part.key] : ""),
                                        off: () => !place.here && !kept,
                                        get: () => kept, set: on => root.known.setPart(place.placeId, part.key, on)
                                    };
                                }
                            }
                        ]
                    }

                    NameRow {
                        of: place.placeId
                        value: place.modelData.name
                        onNamed: title => root.known.changePlace(place.placeId, { name: title })
                    }

                    RowTable {
                        table: [
                            {
                                actions: () => [
                                    { text: Tr.tr("I am here now"), off: place.here, run: () => root.known.hereIs(place.placeId) },
                                    { text: Tr.tr("Rename"), run: () => root.naming = place.placeId },
                                    { text: Tr.tr("Forget"), run: () => root.forget(() => root.known.forgetPlace(place.placeId)) }
                                ]
                            }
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

                    RowTable {
                        table: [
                            {
                                icon: "link", text: Tr.tr("When it is connected"),
                                shown: () => display.modelData.kind !== "panel", choices: () => root.known?.screenModes, otherwise: Tr.tr("Ask me"),
                                get: () => display.modelData.mode, set: value => root.known.setMode(display.key, value)
                            }
                        ]
                    }

                    NameRow {
                        of: display.key
                        value: display.modelData.name
                        onNamed: title => root.known.renameScreen(display.key, title)
                    }

                    RowTable {
                        table: [
                            {
                                actions: () => [
                                    ...(display.modelData.here && root.displayPage >= 0 ? [{ text: Tr.tr("Change"), run: () => root.nState.go(root.displayPage) }] : []),
                                    { text: Tr.tr("Rename"), run: () => root.naming = display.key },
                                    { text: Tr.tr("Forget"), run: () => root.forget(() => root.known.forgetScreen(display.key)) }
                                ]
                            }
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

                SettingRows {
                    first: true
                    table: [
                        {
                            icon: "check", text: Tr.tr("Use when connected"), about: Tr.tr("Unplugged, the one before is used again"),
                            get: () => sound.modelData.use, set: on => root.known.setUse(sound.soundId, on)
                        }
                    ]
                }
            }
        }
    }

    Group {
        visible: (root.known?.notMice.length ?? 0) > 0 || Boolean(root.known?.padOff)
        title: Tr.tr("Touchpad & keyboard")

        RowTable {
            table: [
                {
                    icon: "touchpad", text: Tr.tr("Turn the touchpad off while a mouse is connected"),
                    shown: () => Boolean(root.known?.padOff) || Boolean(root.known?.devices.some(d => d.kind === "touchpad")),
                    get: () => root.known?.padOff, set: on => root.known.setPadOff(on)
                },
                {
                    icon: "keyboard", text: Tr.tr("Turn the laptop's keyboard off while another one is used"), about: () => root.inputs?.laptopKeysSays,
                    shown: () => root.inputs?.laptopKeysThere ?? false,
                    get: () => root.inputs?.values.laptopKeysRest, set: on => root.inputs.set("laptopKeysRest", on)
                }
            ]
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

                SettingRows {
                    first: true
                    table: [
                        {
                            icon: "speed", text: Tr.tr("Pointer speed"),
                            shown: () => device.facts.pointer, low: -1, high: 1, step: 0.1, words: speed => String(Math.round(speed * 10)),
                            get: () => device.facts.speed, set: speed => root.known.setInput(device.name, { speed })
                        },
                        {
                            icon: "mouse", text: Tr.tr("Natural scrolling"),
                            shown: () => device.facts.pointer,
                            get: () => device.facts.natural, set: on => root.known.setInput(device.name, { natural: on })
                        },
                        {
                            icon: "keyboard", text: Tr.tr("Keyboard layout"),
                            shown: () => !device.facts.pointer, choices: () => root.layouts, otherwise: Tr.tr("Like all others"),
                            get: () => device.facts.own.layout, set: value => root.known.setInput(device.name, { layout: value })
                        }
                    ]
                }
            }
        }
    }

    SettingRows {
        title: Tr.tr("For another computer")
        table: [
            {
                icon: "hard_drive", text: Tr.tr("Save to a file"),
                about: () => root.known?.failed ? "" : root.known?.message || Tr.tr("Displays, places and devices, as a file in Documents"),
                actions: () => [
                    { text: Tr.tr("Without serials"), run: () => root.known.exportFile(true) },
                    { text: Tr.tr("Everything"), run: () => root.known.exportFile(false) }
                ]
            },
            { note: Tr.tr("Without serials the displays are still known again; sound and input devices stay out") },
            { note: () => root.known?.failed ? root.known.message : "", bad: true },
            {
                each: () => root.known?.files,
                row: file => ({ icon: "description", text: file.name, about: file.path, actions: [{ text: Tr.tr("Add what is in it"), run: () => root.known.importFile(file.path) }] })
            }
        ]
    }
}
