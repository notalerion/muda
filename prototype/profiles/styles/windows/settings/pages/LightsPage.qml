// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

Page {
    id: root

    readonly property var hw: root.services?.hardware ?? null
    readonly property var shown: root.hw?.lightsShown ?? []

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

            width: root.width
            spacing: 4

            LampChoice {
                id: lamp

                hardware: root.hw
                index: part.index
            }

            Heading {
                page: root
                text: root.hw?.together ? root.tr("All lights") : root.tr(lamp.light?.name ?? "")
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
                        p.light = Qt.binding(() => lamp.light);
                        p.pick = Qt.binding(() => lamp.byZone);
                        p.chosen = Qt.binding(() => lamp.zone);
                        p.radius = 8;
                        p.off = Qt.binding(() => root.kit.cardColor);
                        p.line = Qt.binding(() => root.kit.inputBorder);
                        p.ink = Qt.binding(() => root.kit.fg);
                    }

                    Connections {
                        function onPicked(index: int): void {
                            lamp.zone = index;
                        }

                        target: pic.item
                    }
                }
            }

            SwitchRow {
                page: root
                enabled: Boolean(lamp.light?.usable)
                icon: "lightbulb"
                title: root.tr("Light")
                sub: lamp.light?.why || (root.hw?.dark ? root.tr("Dark now, by the rules below") : lamp.light?.tried || lamp.light?.driver === "generic" ? "" : root.tr("Works through %1. Not tried on a real one yet.").arg(lamp.light?.through ?? ""))
                on: lamp.look.on === true
                onMoved: on => lamp.set({ on })
            }

            LevelRow {
                page: root
                visible: Boolean(lamp.light?.hasLevel)
                enabled: Boolean(lamp.light?.usable)
                icon: "brightness"
                title: root.tr("Brightness")
                level: (lamp.look.level ?? 0) / 100
                onMoved: level => root.hw.setLevelPart(lamp.light.id, level)
            }

            Expander {
                page: root
                visible: (lamp.light?.effects.length ?? 0) > 0
                open: true
                icon: "palette"
                title: root.tr("Effects")
                sub: root.tr("Choose a colour theme or effect for your device")
                value: root.tr(lamp.effect?.name ?? "")

                InnerCombo {
                    page: root
                    title: root.tr("Ready looks")
                    otherText: root.tr("Choose")
                    choices: lamp.light ? root.hw.presetChoices(lamp.light.id) : []
                    onPicked: v => root.hw.usePreset(lamp.light.id, v)
                }
                InnerCombo {
                    page: root
                    title: root.tr("Effect")
                    otherText: root.tr("Choose")
                    choices: lamp.light ? root.hw.effectChoices(lamp.light.id) : []
                    value: lamp.look.effect
                    onPicked: v => root.hw.chooseEffect(lamp.light.id, v)
                }
                Repeater {
                    model: root.hw?.listSettings(lamp.effect) ?? []

                    InnerCombo {
                        required property var modelData

                        page: root
                        title: modelData.name
                        choices: modelData.choices
                        value: root.hw.settingOf(lamp.light.id, modelData)
                        onPicked: v => root.hw.setSetting(lamp.light.id, modelData.id, v)
                    }
                }
                Repeater {
                    model: root.hw?.rangeSettings(lamp.effect) ?? []

                    InnerSlider {
                        required property var modelData

                        page: root
                        title: modelData.name
                        value: Math.round(root.hw.settingPart(lamp.light.id, modelData) * 100)
                        onPicked: v => root.hw.setSettingPart(lamp.light.id, modelData, v / 100)
                    }
                }
                InnerCombo {
                    page: root
                    visible: (lamp.effect?.colors ?? 0) > 0
                    title: root.tr("Colors from")
                    choices: lamp.light ? root.hw.sourceChoices(lamp.light.id) : []
                    value: lamp.light ? root.hw.sourceOf(lamp.light.id) : null
                    onPicked: v => root.hw.setSource(lamp.light.id, v)
                }
                InnerColor {
                    page: root
                    visible: lamp.ownColours
                    title: lamp.picked ? root.tr(lamp.picked.name) : root.tr("Main color")
                    sub: lamp.byZone ? root.tr("Click a part of the picture to give it its own") : ""
                    colors: root.hw?.palette ?? []
                    value: lamp.color
                    onPicked: color => lamp.setColor(color)
                }
                Item {
                    visible: lamp.ownColours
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
                            f.value = Qt.binding(() => lamp.color);
                        }

                        Connections {
                            function onPicked(color: string): void {
                                lamp.setColor(color);
                            }

                            target: field.item
                        }
                    }
                }
                InnerColor {
                    page: root
                    visible: (lamp.effect?.colors ?? 0) > 1 && !lamp.look.palette
                    title: root.tr("Secondary color")
                    colors: root.hw?.palette ?? []
                    value: lamp.look.color2 ?? ""
                    onPicked: color => lamp.set({ color2: color, on: true })
                }
                InnerRow {
                    page: root
                    visible: lamp.blends
                    title: root.tr("Blend from left to right")

                    PushButton {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        page: root
                        text: root.tr("Blend")
                        onClicked: lamp.blend()
                    }
                }
                InnerCombo {
                    page: root
                    visible: Boolean(lamp.effect?.speed)
                    title: root.tr("Effect speed")
                    choices: root.hw?.speeds ?? []
                    value: lamp.look.speed
                    onPicked: v => lamp.set({ speed: v })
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
            model: root.hw?.reactions ?? []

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
        choices: root.hw?.darkTimes ?? []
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
