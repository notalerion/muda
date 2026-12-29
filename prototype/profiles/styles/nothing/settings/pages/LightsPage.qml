// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null
    readonly property var hw: root.services?.hardware ?? null
    // One stands for all when they are set together
    readonly property var shown: root.hw?.together ? root.hw.lights.filter(l => l.usable).slice(0, 1) : (root.hw?.lights ?? [])

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    Component.onCompleted: root.hw?.refresh()

    Note {
        bad: true
        text: root.hw?.error ?? ""
    }

    Note {
        text: root.shown.length === 0 ? root.tr("No light was found that can be set. Mice, memory and strips are shown when the server of OpenRGB runs.") : ""
    }

    Pill {
        kit: root.kit
        visible: root.shown.length === 0
        enabled: !(root.hw?.asking ?? true)
        text: root.tr("Add it")
        onClicked: root.hw.addDevice()
    }

    Note {
        text: root.shown.length === 0 ? root.hw?.answer?.text ?? "" : ""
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
            spacing: 6

            Group {
                kit: root.kit
                title: root.hw?.together ? root.tr("All lights") : root.tr(part.light?.name ?? "")

                Item {
                    width: parent.width
                    height: pic.height + 28

                    Loader {
                        id: pic

                        x: 18
                        width: parent.width - 36
                        height: (item as Item)?.implicitHeight ?? 60
                        sourceComponent: root.hw?.lightPicture ?? null
                        onLoaded: {
                            const p = item as Item;
                            p.width = Qt.binding(() => pic.width);
                            p.light = Qt.binding(() => part.light);
                            p.pick = Qt.binding(() => part.byZone);
                            p.chosen = Qt.binding(() => part.zone);
                            p.y = 14;
                            p.radius = 12;
                            p.off = Qt.binding(() => root.kit.navActive);
                            p.line = Qt.binding(() => root.kit.cardBorderColor);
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

                Toggle {
                    kit: root.kit
                    enabled: Boolean(part.light?.usable)
                    title: root.tr("On")
                    sub: root.hw?.dark ? root.tr("Dark now, by the rules below") : ""
                    on: part.look.on === true
                    onMoved: on => part.set({ on })
                }

                Level {
                    kit: root.kit
                    visible: Boolean(part.light?.hasLevel)
                    enabled: Boolean(part.light?.usable)
                    title: root.tr("Brightness")
                    level: (part.look.level ?? 0) / 100
                    onMoved: level => part.setLevel(level)
                }

                Choice {
                    kit: root.kit
                    visible: choices.length > 0
                    title: root.tr("Ready looks")
                    otherText: root.tr("Choose")
                    choices: root.hw && part.light ? root.hw.presetsFor(part.light.id).map(p => ({ text: p.name, value: p })) : []
                    onPicked: v => root.hw.usePreset(part.light.id, v)
                }

                Choice {
                    kit: root.kit
                    visible: choices.length > 0
                    title: root.tr("Effect")
                    otherText: root.tr("Choose")
                    choices: (part.light?.effects ?? []).map(e => ({ text: root.tr(e.name), value: e.id }))
                    value: part.look.effect
                    onPicked: v => root.hw.chooseEffect(part.light.id, v)
                }

                Repeater {
                    model: part.effect?.settings ?? []

                    Loader {
                        id: setting

                        required property var modelData

                        width: parent?.width ?? 0
                        z: (item as Choice)?.expanded ? 10 : 0
                        sourceComponent: setting.modelData.choices.length > 0 ? oneOf : amount

                        Component {
                            id: oneOf

                            Choice {
                                kit: root.kit
                                title: root.tr(setting.modelData.name)
                                choices: setting.modelData.choices.map(c => ({ text: root.tr(c.name), value: c.value }))
                                value: root.hw.settingOf(part.light.id, setting.modelData)
                                onPicked: v => root.hw.setSetting(part.light.id, setting.modelData.id, v)
                            }
                        }
                        Component {
                            id: amount

                            Level {
                                kit: root.kit
                                title: root.tr(setting.modelData.name)
                                level: (root.hw.settingOf(part.light.id, setting.modelData) - setting.modelData.min) / (setting.modelData.max - setting.modelData.min)
                                onMoved: level => root.hw.setSetting(part.light.id, setting.modelData.id, Math.round((setting.modelData.min + level * (setting.modelData.max - setting.modelData.min)) * 100) / 100)
                            }
                        }
                    }
                }

                Choice {
                    kit: root.kit
                    visible: (part.effect?.colors ?? 0) > 0
                    title: root.tr("Colours from")
                    choices: [{ text: root.tr("Own"), value: "own" }, { text: root.tr("Accent colour"), value: "accent" }, ...(part.light?.draws ? [{ text: root.tr("Colours of the style"), value: "palette" }] : [])]
                    value: part.look.accent ? "accent" : part.look.palette ? "palette" : "own"
                    onPicked: v => root.hw.setSource(part.light.id, v)
                }

                Swatches {
                    visible: (part.effect?.colors ?? 0) > 0 && !part.look.accent && !part.look.palette
                    title: part.zone >= 0 && part.byZone ? root.tr(part.zones[part.zone].name) : root.tr("Colour")
                    sub: part.byZone ? root.tr("Click a part of the picture") : ""
                    current: part.zone >= 0 && part.byZone ? part.colorOf(part.zone) : part.look.color ?? ""
                    onPicked: color => part.setColor(color)
                }

                Item {
                    visible: (part.effect?.colors ?? 0) > 0 && !part.look.accent && !part.look.palette
                    width: parent.width
                    height: 146

                    Loader {
                        id: field

                        x: 18
                        width: parent.width - 36
                        height: 130
                        sourceComponent: root.hw?.colorField ?? null
                        onLoaded: {
                            const f = item as Item;
                            f.radius = 12;
                            f.line = Qt.binding(() => root.kit.cardBorderColor);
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

                Swatches {
                    visible: (part.effect?.colors ?? 0) > 1 && !part.look.palette
                    title: root.tr("Second colour")
                    current: part.look.color2 ?? ""
                    onPicked: color => part.set({ color2: color, on: true })
                }

                Line {
                    kit: root.kit
                    visible: part.byZone && part.look.effect === "static"
                    title: root.tr("Blend from left to right")
                    actions: [{ text: root.tr("Blend"), run: () => root.hw.setGradient(part.light.id, part.colorOf(0), part.colorOf(part.zones.length - 1)) }]
                }

                Choice {
                    kit: root.kit
                    visible: Boolean(part.effect?.speed)
                    title: root.tr("Speed")
                    choices: [{ text: root.tr("Slow"), value: "low" }, { text: root.tr("Medium"), value: "med" }, { text: root.tr("Fast"), value: "high" }]
                    value: part.look.speed
                    onPicked: v => part.set({ speed: v })
                }
            }

            Note {
                text: part.light?.why || (part.light && !part.light.tried && part.light.driver !== "generic" ? root.tr("Works through %1. Not tried on a real one yet.").arg(part.light.through) : "")
            }
        }
    }

    Group {
        kit: root.kit
        visible: root.shown.length > 0
        title: root.tr("Profiles")

        Repeater {
            model: root.hw?.profiles ?? []

            Line {
                id: profile

                required property var modelData

                kit: root.kit
                title: profile.modelData.name
                value: root.hw.profile === profile.modelData.name ? root.tr("On now") : ""
                actions: [
                    { text: root.tr("Use"), off: root.hw.profile === profile.modelData.name, run: () => root.hw.useProfile(profile.modelData.name) },
                    { text: root.tr("Delete"), bad: true, run: () => root.hw.dropProfile(profile.modelData.name) }
                ]
            }
        }

        Entry {
            id: naming

            kit: root.kit
            title: root.tr("Save what shows now, Enter saves")
            hint: root.tr("Name")
            onAccepted: {
                root.hw.saveProfile(naming.text);
                naming.text = "";
            }
        }
    }

    Group {
        kit: root.kit
        visible: root.hw?.canDraw ?? false
        title: root.tr("Reacting")

        Repeater {
            model: [
                { key: "keys", title: root.tr("Typed keys glow"), sub: root.hw?.keysWhy || root.tr("Only where a key was pressed, never which one; nothing is kept") },
                { key: "heat", title: root.tr("Heat of the processor as a bar"), sub: "" },
                { key: "volume", title: root.tr("Volume as a bar while it changes"), sub: "" },
                { key: "brightness", title: root.tr("Screen brightness as a bar while it changes"), sub: "" },
                { key: "jobs", title: root.tr("A colour when a job ends"), sub: root.tr("In a terminal: make; muda device job $?") }
            ]

            Toggle {
                required property var modelData

                kit: root.kit
                title: modelData.title
                sub: modelData.sub
                on: root.hw.react[modelData.key]
                onMoved: on => root.hw.setReact(modelData.key, on)
            }
        }
    }

    Group {
        kit: root.kit
        visible: root.shown.length > 0
        title: root.tr("When")

        Toggle {
            kit: root.kit
            visible: (root.hw?.lights.length ?? 0) > 1
            title: root.tr("All lights together")
            on: root.hw?.together ?? false
            onMoved: on => root.hw.setOption("together", on)
        }

        Choice {
            kit: root.kit
            title: root.tr("Off when nobody is there")
            choices: [0, 1, 2, 5, 10, 30].map(n => ({ text: n === 0 ? root.tr("Never") : n === 1 ? root.tr("After 1 minute") : root.tr("After %1 minutes").arg(n), value: n }))
            value: root.hw?.darkAfter ?? 0
            onPicked: v => root.hw.setOption("darkAfter", v)
        }

        Toggle {
            kit: root.kit
            visible: Boolean(root.hw?.machine.battery)
            title: root.tr("Off on battery")
            on: root.hw?.darkOnBattery ?? false
            onMoved: on => root.hw.setOption("darkOnBattery", on)
        }

        Toggle {
            kit: root.kit
            visible: root.hw?.machine.kind === "laptop"
            title: root.tr("Off with the lid closed")
            on: root.hw?.darkLid ?? false
            onMoved: on => root.hw.setOption("darkLid", on)
        }

        Toggle {
            kit: root.kit
            title: root.tr("Off while the screen is locked")
            on: root.hw?.darkLocked ?? false
            onMoved: on => root.hw.setOption("darkLocked", on)
        }

        Toggle {
            kit: root.kit
            title: root.tr("Own lights for each style")
            on: root.hw?.perStyle ?? false
            onMoved: on => root.hw.setOption("perStyle", on)
        }
    }

    component Swatches: Line {
        id: line

        property string current: ""

        signal picked(color: string)

        kit: root.kit

        Loader {
            id: dots

            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: root.hw?.swatches ?? null
            onLoaded: {
                const s = item as Item;
                s.size = 20;
                s.value = Qt.binding(() => line.current);
                s.ink = Qt.binding(() => root.kit.fg);
                s.line = Qt.binding(() => root.kit.cardBorderColor);
                s.field = Qt.binding(() => root.kit.inputBg);
                s.fieldRadius = 12;
                s.font = Qt.font({ family: root.kit.monoFont, pixelSize: 11 });
            }

            Connections {
                function onPicked(color: string): void {
                    line.picked(color);
                }

                target: dots.item
            }
        }
    }

    component Note: Text {
        property bool bad: false

        visible: text !== ""
        width: root.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: (bad ? root.kit?.danger : root.kit?.subfg) ?? "#8c8c8c"
        font.family: root.kit?.monoFont ?? "Space Mono"
        font.pixelSize: 12
    }
}
