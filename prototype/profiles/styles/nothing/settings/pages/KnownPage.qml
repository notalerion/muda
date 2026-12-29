// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Known screens and places: what is remembered of each, and what comes back with it
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var known: root.services?.known ?? null
    // What is open, and what is being renamed
    property string opened: ""
    property string naming: ""

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function turn(id: string): void {
        root.naming = "";
        root.opened = root.opened === id ? "" : id;
    }

    Component.onCompleted: {
        root.known?.readDevices();
        root.known?.findFiles();
        root.services?.printers?.refresh();
        root.opened = root.known?.placeId ?? "";
    }

    Group {
        kit: root.kit
        title: root.tr("Places")

        Line {
            visible: !root.known?.place
            kit: root.kit
            title: root.tr("This place is not known")
            sub: root.known?.canAddPlace ? root.tr("Known again by its displays, dock or network") : root.tr("Connect a display, a dock or a network to know a place again")
            actions: root.known?.canAddPlace ? [["Home", "home"], ["School", "school"], ["Work", "work"], ["Another place", "other"]].map(([name, kind]) => ({ text: root.tr(name), run: () => root.known.addPlace(root.tr(name), kind) })) : []
        }
        Repeater {
            model: root.known?.places ?? []

            Column {
                id: place

                required property var modelData
                readonly property string placeId: place.modelData.id
                readonly property bool here: place.placeId === root.known.placeId

                width: parent?.width ?? 0

                Line {
                    kit: root.kit
                    icon: "bookmark"
                    clickable: true
                    title: place.modelData.name
                    sub: root.known.marks(place.modelData)
                    value: place.here ? root.tr("You are here") : ""
                    onClicked: root.turn(place.placeId)
                }
                Column {
                    width: parent.width
                    visible: root.opened === place.placeId

                    Repeater {
                        model: root.known.placeParts

                        Toggle {
                            id: part

                            required property var modelData

                            kit: root.kit
                            enabled: place.here || on
                            title: part.modelData.title
                            sub: root.known.valueText(part.modelData.key, on ? place.modelData.set[part.modelData.key] : place.here ? root.known.now[part.modelData.key] : "")
                            on: part.modelData.key in (place.modelData.set ?? {})
                            onMoved: v => root.known.setPart(place.placeId, part.modelData.key, v)
                        }
                    }
                    Entry {
                        visible: root.naming === place.placeId
                        kit: root.kit
                        title: root.tr("Name")
                        text: place.modelData.name
                        onAccepted: {
                            if (text.trim() !== "")
                                root.known.changePlace(place.placeId, { name: text.trim() });
                            root.naming = "";
                        }
                    }
                    Line {
                        kit: root.kit
                        title: ""
                        actions: [
                            { text: root.tr("I am here now"), off: place.here, run: () => root.known.hereIs(place.placeId) },
                            { text: root.tr("Rename"), run: () => root.naming = place.placeId },
                            { text: root.tr("Forget"), run: () => root.known.forgetPlace(place.placeId) }
                        ]
                    }
                }
            }
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Displays")
        visible: (root.known?.screens.length ?? 0) > 0

        Repeater {
            model: root.known?.screens ?? []

            Column {
                id: display

                required property var modelData
                readonly property string key: display.modelData.key

                width: parent?.width ?? 0
                z: root.opened === display.key ? 5 : 0

                Line {
                    kit: root.kit
                    icon: "monitor"
                    clickable: true
                    title: display.modelData.name
                    sub: display.modelData.facts.join("  /  ")
                    value: display.modelData.here ? root.tr("Connected") : ""
                    onClicked: root.turn(display.key)
                }
                Column {
                    width: parent.width
                    visible: root.opened === display.key

                    Choice {
                        kit: root.kit
                        visible: display.modelData.kind !== "panel"
                        title: root.tr("When it is connected")
                        otherText: root.tr("Ask me")
                        choices: [
                            { text: root.tr("Extend"), value: "extend" },
                            { text: root.tr("Duplicate"), value: "duplicate" },
                            { text: root.tr("Only this one"), value: "second" }
                        ]
                        value: display.modelData.mode
                        onPicked: v => root.known.setMode(display.key, v)
                    }
                    Entry {
                        visible: root.naming === display.key
                        kit: root.kit
                        title: root.tr("Name")
                        text: display.modelData.name
                        onAccepted: {
                            if (text.trim() !== "")
                                root.known.renameScreen(display.key, text);
                            root.naming = "";
                        }
                    }
                    Line {
                        kit: root.kit
                        title: ""
                        actions: [
                            { text: root.tr("Rename"), run: () => root.naming = display.key },
                            { text: root.tr("Forget"), run: () => root.known.forgetScreen(display.key) }
                        ]
                    }
                }
            }
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Sound devices")
        visible: (root.known?.sounds.length ?? 0) > 0

        Repeater {
            model: root.known?.sounds ?? []

            Toggle {
                id: sound

                required property var modelData

                kit: root.kit
                title: sound.modelData.title
                sub: [root.tr("Use when connected"), sound.modelData.volume >= 0 ? root.tr("Volume %1%").arg(Math.round(sound.modelData.volume * 100)) : ""].filter(Boolean).join("  /  ")
                on: sound.modelData.use
                onMoved: v => root.known.setUse(sound.modelData.id, v)
            }
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Mouse & keyboard")
        visible: (root.known?.devices.length ?? 0) > 0

        Toggle {
            kit: root.kit
            visible: Boolean(root.known?.padOff) || Boolean(root.known?.devices.some(d => d.kind === "touchpad"))
            title: root.tr("Turn the touchpad off while a mouse is connected")
            on: Boolean(root.known?.padOff)
            onMoved: v => root.known.setPadOff(v)
        }
        Repeater {
            model: root.known?.devices ?? []

            Column {
                id: device

                required property var modelData
                readonly property string name: device.modelData.name
                readonly property var own: root.known.inputOf(device.name)
                readonly property bool pointer: device.modelData.kind !== "keyboard"

                width: parent?.width ?? 0
                z: root.opened === device.name ? 5 : 0

                Line {
                    kit: root.kit
                    clickable: true
                    title: device.modelData.title
                    sub: Object.keys(device.own).length > 0 ? root.tr("Has its own settings") : root.tr("Like all others")
                    actions: Object.keys(device.own).length > 0 ? [{ text: root.tr("Like all others"), run: () => root.known.forgetInput(device.name) }] : []
                    onClicked: root.turn(device.name)
                }
                Column {
                    width: parent.width
                    visible: root.opened === device.name

                    SliderRow {
                        width: parent.width
                        kit: root.kit
                        visible: device.pointer
                        control: QtObject {
                            readonly property bool enabled: true
                            readonly property string icon: ""
                            readonly property string label: root.tr("Pointer speed")
                            readonly property real value: ((device.own.speed ?? root.services?.inputs?.values.speed ?? 0) + 1) / 2
                            readonly property string valueLabel: Math.round(value * 20 - 10)

                            function moved(v: real): void {
                                root.known.setInput(device.name, { speed: Math.round(v * 20 - 10) / 10 });
                            }
                        }
                    }
                    Toggle {
                        kit: root.kit
                        visible: device.pointer
                        title: root.tr("Natural scrolling")
                        on: device.own.natural ?? Boolean(root.services?.inputs?.values[device.modelData.kind === "touchpad" ? "touchpadNatural" : "naturalScroll"])
                        onMoved: v => root.known.setInput(device.name, { natural: v })
                    }
                    Choice {
                        kit: root.kit
                        visible: !device.pointer
                        title: root.tr("Keyboard layout")
                        otherText: root.tr("Like all others")
                        choices: (root.services?.layouts?.list ?? []).map(l => ({ text: l.name, value: l.layout }))
                        value: device.own.layout ?? null
                        onPicked: v => root.known.setInput(device.name, { layout: v })
                    }
                }
            }
        }
    }

    Group {
        kit: root.kit
        title: root.tr("For another computer")

        Line {
            kit: root.kit
            title: root.tr("Save to a file")
            sub: root.known?.message || root.tr("Displays, places and devices, as a file in Documents")
            bad: Boolean(root.known?.failed)
            actions: [
                { text: root.tr("Without serials"), run: () => root.known.exportFile(true) },
                { text: root.tr("Everything"), run: () => root.known.exportFile(false) }
            ]
        }
        Repeater {
            model: root.known?.files ?? []

            Line {
                id: file

                required property var modelData

                kit: root.kit
                title: file.modelData.name
                sub: file.modelData.path
                actions: [{ text: root.tr("Add what is in it"), run: () => root.known.importFile(file.modelData.path) }]
            }
        }
    }
}
