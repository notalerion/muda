// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var hw: root.services?.hardware ?? null
    // One stands for all when they are set together
    readonly property var shown: root.hw?.together ? root.hw.lights.filter(l => l.usable).slice(0, 1) : (root.hw?.lights ?? [])

    Component.onCompleted: root.hw?.refresh()

    ErrorLabel {
        page: root
        text: root.hw?.error ?? ""
    }

    Label {
        page: root
        visible: root.shown.length === 0
        width: root.width
        wrapMode: Text.Wrap
        soft: true
        text: root.tr("No light was found that can be set. Mice, memory and strips are shown when the server of OpenRGB runs.")
    }

    PushButton {
        page: root
        visible: root.shown.length === 0
        enabled: !(root.hw?.asking ?? true)
        text: root.tr("Add my device")
        onClicked: root.hw.addDevice()
    }
    Label {
        page: root
        visible: root.shown.length === 0 && text !== ""
        width: root.width
        wrapMode: Text.Wrap
        text: root.hw?.answer?.text ?? ""
    }

    Repeater {
        model: root.shown.length

        Column {
            id: part

            required property int index
            readonly property var light: root.shown[part.index] ?? null
            readonly property var look: part.light ? root.hw.look(part.light.id) : ({})
            readonly property var effect: part.light?.effects.find(e => e.id === part.look.effect) ?? null
            readonly property var zones: part.light?.places ?? []
            readonly property bool byZone: part.zones.length > 1 && (part.effect?.colors ?? 0) > 0 && Boolean(part.effect?.zones || part.light?.draws) && !part.look.accent && !part.look.palette
            property int zone: -1

            function set(what: var): void {
                root.hw.setLook(part.light.id, what);
            }

            function setLevel(value: real): void {
                const steps = Math.min(100, part.light.steps);
                const level = Math.round(Math.max(1, Math.round(value * steps)) * 100 / steps);
                if (level !== part.look.level)
                    part.set({ level, on: true });
            }

            function setColor(color: string): void {
                if (part.zone >= 0 && part.byZone)
                    root.hw.setZone(part.light.id, part.zones[part.zone].id, color);
                else
                    part.set({ color, zones: ({}), on: true });
            }

            function colorOf(index: int): string {
                return part.look.zones?.[part.zones[index]?.id] ?? part.look.color ?? "#ffffff";
            }

            width: root.width
            spacing: 4

            Heading {
                page: root
                text: root.hw?.together ? root.tr("All lights") : root.tr(part.light?.name ?? "")
            }

            Item {
                width: parent.width
                height: pic.height + 12

                Loader {
                    id: pic

                    x: 0
                    width: parent.width - 0
                    height: (item as Item)?.implicitHeight ?? 64
                    sourceComponent: root.hw?.lightPicture ?? null
                    onLoaded: {
                        const p = item as Item;
                        p.width = Qt.binding(() => pic.width);
                        p.light = Qt.binding(() => part.light);
                        p.pick = Qt.binding(() => part.byZone);
                        p.chosen = Qt.binding(() => part.zone);
                        p.radius = 8;
                        p.off = Qt.binding(() => root.kit.cardColor);
                        p.line = Qt.binding(() => root.kit.inputBorder);
                        p.ink = Qt.binding(() => root.kit.fg);
                    }

                    Connections {
                        function onPicked(index: int): void {
                            part.zone = index;
                        }

                        target: pic.item
                    }
                }
            }

            SwitchRow {
                page: root
                enabled: Boolean(part.light?.usable)
                icon: "lightbulb"
                title: root.tr("Light")
                sub: part.light?.why || (root.hw?.dark ? root.tr("Dark now, by the rules below") : part.light?.tried || part.light?.driver === "generic" ? "" : root.tr("Works through %1. Not tried on a real one yet.").arg(part.light?.through ?? ""))
                on: part.look.on === true
                onMoved: on => part.set({ on })
            }

            LevelRow {
                page: root
                visible: Boolean(part.light?.hasLevel)
                enabled: Boolean(part.light?.usable)
                icon: "brightness"
                title: root.tr("Brightness")
                level: (part.look.level ?? 0) / 100
                onMoved: level => part.setLevel(level)
            }

            Expander {
                page: root
                visible: (part.light?.effects.length ?? 0) > 0
                open: true
                icon: "palette"
                title: root.tr("Effects")
                sub: root.tr("Choose a colour theme or effect for your device")
                value: root.tr(part.effect?.name ?? "")

                InnerCombo {
                    page: root
                    title: root.tr("Ready looks")
                    otherText: root.tr("Choose")
                    choices: root.hw && part.light ? root.hw.presetsFor(part.light.id).map(p => ({ text: p.name, value: p })) : []
                    onPicked: v => root.hw.usePreset(part.light.id, v)
                }
                InnerCombo {
                    page: root
                    title: root.tr("Effect")
                    otherText: root.tr("Choose")
                    choices: (part.light?.effects ?? []).map(e => ({ text: root.tr(e.name), value: e.id }))
                    value: part.look.effect
                    onPicked: v => root.hw.chooseEffect(part.light.id, v)
                }
                Repeater {
                    model: (part.effect?.settings ?? []).filter(s => s.choices.length > 0)

                    InnerCombo {
                        required property var modelData

                        page: root
                        title: root.tr(modelData.name)
                        choices: modelData.choices.map(c => ({ text: root.tr(c.name), value: c.value }))
                        value: root.hw.settingOf(part.light.id, modelData)
                        onPicked: v => root.hw.setSetting(part.light.id, modelData.id, v)
                    }
                }
                Repeater {
                    model: (part.effect?.settings ?? []).filter(s => s.choices.length === 0)

                    InnerSlider {
                        required property var modelData

                        page: root
                        title: root.tr(modelData.name)
                        value: Math.round((root.hw.settingOf(part.light.id, modelData) - modelData.min) / (modelData.max - modelData.min) * 100)
                        onPicked: v => root.hw.setSetting(part.light.id, modelData.id, Math.round((modelData.min + v / 100 * (modelData.max - modelData.min)) * 100) / 100)
                    }
                }
                InnerCombo {
                    page: root
                    visible: (part.effect?.colors ?? 0) > 0
                    title: root.tr("Colors from")
                    choices: [{ text: root.tr("Own"), value: "own" }, { text: root.tr("Accent colour"), value: "accent" }, ...(part.light?.draws ? [{ text: root.tr("Colours of the style"), value: "palette" }] : [])]
                    value: part.look.accent ? "accent" : part.look.palette ? "palette" : "own"
                    onPicked: v => root.hw.setSource(part.light.id, v)
                }
                InnerColor {
                    page: root
                    visible: (part.effect?.colors ?? 0) > 0 && !part.look.accent && !part.look.palette
                    title: part.zone >= 0 && part.byZone ? root.tr(part.zones[part.zone].name) : root.tr("Main color")
                    sub: part.byZone ? root.tr("Click a part of the picture to give it its own") : ""
                    colors: root.hw?.palette ?? []
                    value: part.zone >= 0 && part.byZone ? part.colorOf(part.zone) : part.look.color ?? ""
                    onPicked: color => part.setColor(color)
                }
                Item {
                    visible: (part.effect?.colors ?? 0) > 0 && !part.look.accent && !part.look.palette
                    width: parent.width
                    height: 156

                    Loader {
                        id: field

                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        y: 10
                        width: Math.min(360, parent.width - 32)
                        height: 136
                        sourceComponent: root.hw?.colorField ?? null
                        onLoaded: {
                            const f = item as Item;
                            f.radius = 4;
                            f.line = Qt.binding(() => root.kit.inputBorder);
                            f.value = Qt.binding(() => part.zone >= 0 && part.byZone ? part.colorOf(part.zone) : part.look.color ?? "");
                        }

                        Connections {
                            function onPicked(color: string): void {
                                part.setColor(color);
                            }

                            target: field.item
                        }
                    }
                }
                InnerColor {
                    page: root
                    visible: (part.effect?.colors ?? 0) > 1 && !part.look.palette
                    title: root.tr("Secondary color")
                    colors: root.hw?.palette ?? []
                    value: part.look.color2 ?? ""
                    onPicked: color => part.set({ color2: color, on: true })
                }
                InnerRow {
                    page: root
                    visible: part.byZone && part.look.effect === "static"
                    title: root.tr("Blend from left to right")

                    PushButton {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        page: root
                        text: root.tr("Blend")
                        onClicked: root.hw.setGradient(part.light.id, part.colorOf(0), part.colorOf(part.zones.length - 1))
                    }
                }
                InnerCombo {
                    page: root
                    visible: Boolean(part.effect?.speed)
                    title: root.tr("Effect speed")
                    choices: [{ text: root.tr("Slow"), value: "low" }, { text: root.tr("Medium"), value: "med" }, { text: root.tr("Fast"), value: "high" }]
                    value: part.look.speed
                    onPicked: v => part.set({ speed: v })
                }
            }
        }
    }

    Expander {
        page: root
        visible: root.shown.length > 0
        icon: "palette"
        title: root.tr("Profiles")
        sub: root.tr("Save what shows now and come back to it")
        value: root.hw?.profile ?? ""

        Repeater {
            model: root.hw?.profiles ?? []

            InnerRow {
                id: profile

                required property var modelData

                page: root
                title: profile.modelData.name

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    PushButton {
                        page: root
                        enabled: root.hw.profile !== profile.modelData.name
                        text: root.tr("Use")
                        onClicked: root.hw.useProfile(profile.modelData.name)
                    }
                    PushButton {
                        page: root
                        text: root.tr("Delete")
                        onClicked: root.hw.dropProfile(profile.modelData.name)
                    }
                }
            }
        }
        InnerRow {
            page: root
            title: root.tr("New profile")

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                TextBox {
                    id: naming

                    function save(): void {
                        root.hw.saveProfile(naming.text);
                        naming.text = "";
                    }

                    page: root
                    hint: root.tr("Name")
                    onAccepted: naming.save()
                }
                PushButton {
                    page: root
                    enabled: naming.text.trim() !== ""
                    text: root.tr("Save")
                    onClicked: naming.save()
                }
            }
        }
    }
    Expander {
        page: root
        visible: root.hw?.canDraw ?? false
        icon: "keyboard"
        title: root.tr("Reacting")
        sub: root.tr("To typed keys, heat, volume, brightness and jobs")

        Repeater {
            model: [
                { key: "keys", title: root.tr("Typed keys glow"), sub: root.hw?.keysWhy || root.tr("Only where a key was pressed, never which one; nothing is kept") },
                { key: "heat", title: root.tr("Heat of the processor as a bar"), sub: "" },
                { key: "volume", title: root.tr("Volume as a bar while it changes"), sub: "" },
                { key: "brightness", title: root.tr("Screen brightness as a bar while it changes"), sub: "" },
                { key: "jobs", title: root.tr("A colour when a job ends"), sub: root.tr("In a terminal: make; muda device job $?") }
            ]

            InnerSwitch {
                required property var modelData

                page: root
                title: modelData.title
                sub: modelData.sub
                on: root.hw.react[modelData.key]
                onMoved: on => root.hw.setReact(modelData.key, on)
            }
        }
    }

    Heading {
        page: root
        visible: root.shown.length > 0
        text: root.tr("When")
    }
    SwitchRow {
        page: root
        visible: (root.hw?.lights.length ?? 0) > 1
        title: root.tr("Use one choice for all devices")
        on: root.hw?.together ?? false
        onMoved: on => root.hw.setOption("together", on)
    }
    ComboRow {
        page: root
        visible: root.shown.length > 0
        title: root.tr("Turn off when nobody is there")
        choices: [0, 1, 2, 5, 10, 30].map(n => ({ text: n === 0 ? root.tr("Never") : n === 1 ? root.tr("After 1 minute") : root.tr("After %1 minutes").arg(n), value: n }))
        value: root.hw?.darkAfter ?? 0
        onPicked: v => root.hw.setOption("darkAfter", v)
    }
    SwitchRow {
        page: root
        visible: root.shown.length > 0 && Boolean(root.hw?.machine.battery)
        title: root.tr("Turn off on battery")
        on: root.hw?.darkOnBattery ?? false
        onMoved: on => root.hw.setOption("darkOnBattery", on)
    }
    SwitchRow {
        page: root
        visible: root.shown.length > 0 && root.hw?.machine.kind === "laptop"
        title: root.tr("Turn off with the lid closed")
        on: root.hw?.darkLid ?? false
        onMoved: on => root.hw.setOption("darkLid", on)
    }
    SwitchRow {
        page: root
        visible: root.shown.length > 0
        title: root.tr("Turn off while the screen is locked")
        on: root.hw?.darkLocked ?? false
        onMoved: on => root.hw.setOption("darkLocked", on)
    }
    SwitchRow {
        page: root
        visible: root.shown.length > 0
        title: root.tr("Own lights for each style")
        on: root.hw?.perStyle ?? false
        onMoved: on => root.hw.setOption("perStyle", on)
    }
}
