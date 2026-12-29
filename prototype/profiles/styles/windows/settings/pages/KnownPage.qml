// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Known screens and places: what is remembered of each, and what comes back with it
Page {
    id: root

    readonly property var known: root.services?.known ?? null
    readonly property var kinds: [
        { text: root.tr("Home"), value: "home" },
        { text: root.tr("School"), value: "school" },
        { text: root.tr("Work"), value: "work" },
        { text: root.tr("Another place"), value: "other" }
    ]

    Component.onCompleted: {
        root.known?.readDevices();
        root.known?.findFiles();
        root.services?.printers?.refresh();
    }

    // --- Places
    LinkRow {
        page: root
        arrow: false
        icon: "home"
        title: root.known?.place ? root.known.place.name : root.tr("This place is not known")
        sub: root.known?.place ? root.tr("You are here") : root.known?.canAddPlace ? root.tr("Known again by its displays, dock or network") : root.tr("Connect a display, a dock or a network to know a place again")

        PushButton {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            page: root
            primary: true
            visible: Boolean(root.known?.canAddPlace)
            text: root.tr("Remember this place")
            onClicked: adding.open()
        }
    }

    Dialog {
        id: adding

        page: root
        title: root.tr("Remember this place")
        accept: root.tr("Save")
        ready: placeName.text.trim() !== ""
        onAccepted: root.known.addPlace(placeName.text, root.kinds.find(k => k.text === placeName.text)?.value ?? "other")

        Row {
            spacing: 8
            bottomPadding: 8

            Repeater {
                model: root.kinds.slice(0, 3)

                PushButton {
                    required property var modelData

                    page: root
                    text: modelData.text
                    onClicked: placeName.text = modelData.text
                }
            }
        }
        Field {
            id: placeName

            width: parent.width
            page: root
            label: root.tr("Name")
        }
    }

    Heading {
        page: root
        visible: (root.known?.places.length ?? 0) > 0
        text: root.tr("Places")
    }
    Repeater {
        model: root.known?.places ?? []

        Expander {
            id: place

            required property var modelData
            readonly property bool here: place.modelData.id === root.known.placeId

            page: root
            icon: "home"
            title: place.modelData.name
            sub: root.known.marks(place.modelData)
            value: place.here ? root.tr("You are here") : ""
            open: place.here

            InnerRow {
                page: root
                heading: true
                title: root.tr("Set by itself at this place")
                sub: place.here ? root.tr("As it is now; what you change here is kept for this place") : root.tr("Can be switched on while you are there")
            }
            Repeater {
                model: root.known.placeParts

                InnerRow {
                    id: part

                    required property var modelData
                    readonly property bool on: part.modelData.key in (place.modelData.set ?? {})

                    page: root
                    title: part.modelData.title
                    sub: root.known.valueText(part.modelData.key, part.on ? place.modelData.set[part.modelData.key] : place.here ? root.known.now[part.modelData.key] : "")

                    RowSwitch {
                        page: root
                        anchors.rightMargin: 16
                        enabled: place.here || part.on
                        opacity: enabled ? 1 : 0.4
                        on: part.on
                        onMoved: v => root.known.setPart(place.modelData.id, part.modelData.key, v)
                    }
                }
            }
            Buttons {
                PushButton {
                    page: root
                    visible: !place.here
                    text: root.tr("I am here now")
                    onClicked: root.known.hereIs(place.modelData.id)
                }
                PushButton {
                    page: root
                    text: root.tr("Rename")
                    onClicked: naming.ask(place.modelData.name, name => root.known.changePlace(place.modelData.id, { name }))
                }
                PushButton {
                    page: root
                    text: root.tr("Forget")
                    onClicked: root.known.forgetPlace(place.modelData.id)
                }
            }
        }
    }

    // --- Screens
    Heading {
        page: root
        text: root.tr("Displays")
    }
    Repeater {
        model: root.known?.screens ?? []

        Expander {
            id: display

            required property var modelData

            page: root
            icon: display.modelData.kind === "panel" ? "laptop" : "monitor"
            title: display.modelData.name
            sub: display.modelData.facts.join("  |  ")
            value: display.modelData.here ? root.tr("Connected") : ""

            InnerCombo {
                page: root
                visible: display.modelData.kind !== "panel"
                title: root.tr("When it is connected")
                choices: [
                    { text: root.tr("Ask me"), value: "" },
                    { text: root.tr("Extend"), value: "extend" },
                    { text: root.tr("Duplicate"), value: "duplicate" },
                    { text: root.tr("Only this one"), value: "second" }
                ].slice(display.modelData.mode === "" ? 0 : 1)
                value: display.modelData.mode
                onPicked: v => {
                    if (v !== "")
                        root.known.setMode(display.modelData.key, v);
                }
            }
            InnerRow {
                page: root
                title: root.tr("What is remembered")
                sub: display.modelData.facts.join(", ") || root.tr("Nothing yet")
            }
            Buttons {
                PushButton {
                    page: root
                    visible: display.modelData.here
                    text: root.tr("Change")
                    onClicked: root.go(1020, -1)
                }
                PushButton {
                    page: root
                    text: root.tr("Rename")
                    onClicked: naming.ask(display.modelData.name, name => root.known.renameScreen(display.modelData.key, name))
                }
                PushButton {
                    page: root
                    text: root.tr("Forget")
                    onClicked: root.known.forgetScreen(display.modelData.key)
                }
            }
        }
    }

    // --- Sound
    Heading {
        page: root
        visible: (root.known?.sounds.length ?? 0) > 0
        text: root.tr("Sound devices")
    }
    Repeater {
        model: root.known?.sounds ?? []

        Expander {
            id: sound

            required property var modelData

            page: root
            icon: /head(set|phone)/i.test(sound.modelData.title) ? "headphones" : "volume_up"
            title: sound.modelData.title
            sub: sound.modelData.volume >= 0 ? root.tr("Volume %1%").arg(Math.round(sound.modelData.volume * 100)) : ""
            value: sound.modelData.now ? root.tr("In use") : sound.modelData.here ? root.tr("Connected") : ""

            InnerRow {
                page: root
                title: root.tr("Use when connected")
                sub: root.tr("Unplugged, the one before is used again")

                RowSwitch {
                    page: root
                    anchors.rightMargin: 16
                    on: sound.modelData.use
                    onMoved: v => root.known.setUse(sound.modelData.id, v)
                }
            }
            Buttons {
                PushButton {
                    page: root
                    text: root.tr("Forget")
                    onClicked: root.known.forgetSound(sound.modelData.id)
                }
            }
        }
    }

    // --- Mouse and keyboard
    Heading {
        page: root
        visible: (root.known?.devices.length ?? 0) > 0
        text: root.tr("Mouse & keyboard")
    }
    SwitchRow {
        page: root
        visible: Boolean(root.known?.padOff) || Boolean(root.known?.devices.some(d => d.kind === "touchpad"))
        icon: "touchpad"
        title: root.tr("Turn the touchpad off while a mouse is connected")
        on: Boolean(root.known?.padOff)
        onMoved: v => root.known.setPadOff(v)
    }
    Repeater {
        model: root.known?.devices ?? []

        Expander {
            id: device

            required property var modelData
            readonly property var own: root.known.inputOf(device.modelData.name)
            readonly property bool pointer: device.modelData.kind !== "keyboard"

            page: root
            icon: device.modelData.kind === "keyboard" ? "keyboard" : device.modelData.kind === "touchpad" ? "touchpad" : "mouse"
            title: device.modelData.title
            sub: Object.keys(device.own).length > 0 ? root.tr("Has its own settings") : root.tr("Like all others")

            InnerSlider {
                page: root
                visible: device.pointer
                title: root.tr("Pointer speed")
                from: -10
                to: 10
                value: Math.round((device.own.speed ?? root.services?.inputs?.values.speed ?? 0) * 10)
                onPicked: v => root.known.setInput(device.modelData.name, { speed: v / 10 })
            }
            InnerRow {
                page: root
                visible: device.pointer
                title: root.tr("Natural scrolling")

                RowSwitch {
                    page: root
                    anchors.rightMargin: 16
                    on: device.own.natural ?? Boolean(root.services?.inputs?.values[device.modelData.kind === "touchpad" ? "touchpadNatural" : "naturalScroll"])
                    onMoved: v => root.known.setInput(device.modelData.name, { natural: v })
                }
            }
            InnerCombo {
                page: root
                visible: !device.pointer
                title: root.tr("Keyboard layout")
                otherText: root.tr("Like all others")
                choices: (root.services?.layouts?.list ?? []).map(l => ({ text: l.name, value: l.layout }))
                value: device.own.layout ?? null
                onPicked: v => root.known.setInput(device.modelData.name, { layout: v })
            }
            Buttons {
                visible: Object.keys(device.own).length > 0

                PushButton {
                    page: root
                    text: root.tr("Like all others")
                    onClicked: root.known.forgetInput(device.modelData.name)
                }
            }
        }
    }

    // --- Another computer
    Heading {
        page: root
        text: root.tr("For another computer")
    }
    Expander {
        page: root
        icon: "storage"
        title: root.tr("Save to a file")
        sub: root.tr("Displays, places and devices, as a file in Documents")

        InnerRow {
            page: root
            title: root.tr("Leave out serial numbers")
            sub: root.tr("The displays are still known again; sound and input devices stay out")

            RowSwitch {
                id: hide

                page: root
                anchors.rightMargin: 16
                on: true
                onMoved: v => on = v
            }
        }
        Buttons {
            PushButton {
                page: root
                text: root.tr("Save")
                onClicked: root.known.exportFile(hide.on)
            }
        }
    }
    Repeater {
        model: root.known?.files ?? []

        LinkRow {
            id: file

            required property var modelData

            page: root
            arrow: false
            icon: "folder"
            title: file.modelData.name
            sub: file.modelData.path

            PushButton {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                page: root
                text: root.tr("Add what is in it")
                onClicked: root.known.importFile(file.modelData.path)
            }
        }
    }
    Label {
        page: root
        width: root.width
        topPadding: 8
        wrapMode: Text.Wrap
        visible: text !== ""
        soft: !root.known?.failed
        text: root.known?.message ?? ""
    }

    Dialog {
        id: naming

        property var done: null

        function ask(now: string, done: var): void {
            newName.text = now;
            naming.done = done;
            naming.open();
        }

        page: root
        title: root.tr("Rename")
        accept: root.tr("Save")
        ready: newName.text.trim() !== ""
        onAccepted: naming.done(newName.text.trim())

        Field {
            id: newName

            width: parent.width
            page: root
        }
    }

    // The buttons at the end of a card
    component Buttons: Item {
        default property alias content: line.data

        width: parent?.width ?? 0
        height: 64

        Row {
            id: line

            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
        }
    }
}
