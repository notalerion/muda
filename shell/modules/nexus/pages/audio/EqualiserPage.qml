// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.modules.nexus
import qs.modules.nexus.common

// The equaliser of every output: on or off, presets, ten bands on the curve that is heard
RowsPage {
    id: root

    readonly property var eq: SettingsKit.services?.equaliser ?? null
    property string chosen: ""
    // The output in use until another one is chosen here
    readonly property string key: root.eq?.output(root.chosen) ? root.chosen : (root.eq?.current ?? "")
    readonly property bool able: root.eq?.output(root.key)?.able ?? false
    readonly property bool on: root.eq?.isOn(root.key) ?? false
    readonly property string preset: root.eq?.preset(root.key) ?? ""
    readonly property real lowered: root.eq?.lowering(root.key) ?? 0

    title: Tr.tr("Equaliser")
    reads: root.eq

    Group {
        first: true

        RowTable {
            page: root
            table: [
                {
                    icon: () => /headphone|headset|bluez/i.test(root.key) ? "headphones" : "speaker", text: Tr.tr("For"),
                    long: true, choices: () => (root.eq?.outputs ?? []).map(o => ({ text: o.name, value: o.key })), otherwise: Tr.tr("No output device found"),
                    get: () => root.key, set: value => root.chosen = value
                },
                {
                    icon: "tune", text: Tr.tr("Equaliser"),
                    about: () => !root.on ? Tr.tr("Off: the sound is not touched") : root.lowered > 0 ? Tr.tr("Lowered by %1 dB so that nothing gets louder or distorts").arg(root.lowered) : Tr.tr("On"),
                    shown: () => root.able,
                    get: () => root.on, set: on => root.eq.setOn(root.key, on)
                },
                {
                    text: Tr.tr("Preset"),
                    shown: () => root.able, spread: true, choices: () => (root.eq?.presets ?? []).map(p => ({ text: p.name, value: p.id })),
                    get: () => root.on ? root.preset : null, set: id => root.eq.pick(root.key, id)
                }
            ]
        }

        ConnectedRect {
            useKitChrome: true
            visible: root.able
            width: parent?.width ?? 0
            implicitHeight: 280

            Loader {
                id: graph

                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                anchors.leftMargin: SettingsKit.kit?.bareCards ? 0 : Tokens.padding.large
                anchors.rightMargin: anchors.leftMargin
                active: root.able
                sourceComponent: root.eq?.graph ?? null
                onLoaded: {
                    const g = item as Item;
                    g.dotted = Qt.binding(() => Boolean(SettingsKit.kit?.dottedLines));
                    g.thickness = Qt.binding(() => g.dotted ? 4 : 2.5);
                    g.gains = Qt.binding(() => root.eq?.gains(root.key) ?? []);
                    g.lit = Qt.binding(() => root.on);
                    g.accent = Qt.binding(() => SettingsKit.colorValue("fg", Colours.palette.primary));
                    g.ink = Qt.binding(() => SettingsKit.colorValue("fg", Colours.palette.onSurface));
                    g.soft = Qt.binding(() => SettingsKit.colorValue("subfg", Colours.palette.outline));
                    g.grid = Qt.binding(() => SettingsKit.colorValue("mutedFg", Colours.palette.outlineVariant));
                    g.back = Qt.binding(() => SettingsKit.colorValue("bg", Colours.palette.surfaceContainer));
                    g.font = Qt.binding(() => SettingsKit.active ? Qt.font({ family: SettingsKit.kit.monoFont ?? SettingsKit.kit.fontFamily, pixelSize: 11 }) : Tokens.font.label.small);
                }

                Connections {
                    function onMoved(index: int, gain: real): void {
                        root.eq.setBand(root.key, index, gain);
                    }

                    target: graph.item
                }
            }
        }
    }

    NoteText {
        text: root.able ? "" : (root.eq?.missing || root.key === "" ? root.eq?.problem ?? "" : Tr.tr("Not for this device: its channels have no names"))
    }

    SettingRows {
        visible: root.able
        title: Tr.tr("Own presets")
        table: [
            {
                text: Tr.tr("Save this one as"), about: Tr.tr("Enter saves it"),
                hint: Tr.tr("Name"), most: 40,
                take: name => root.eq.save(root.key, name)
            },
            {
                icon: "delete", text: () => Tr.tr("Delete %1").arg(root.eq?.nameOf(root.key) ?? ""), about: Tr.tr("The sound stays as it is"),
                shown: () => root.preset.startsWith("own:"), run: () => root.eq.remove(root.preset)
            },
            { icon: "ios_share", text: Tr.tr("Share"), about: () => root.eq?.message || Tr.tr("Writes it into a file in Documents"), run: () => root.eq.share(root.key) },
            { icon: "folder_open", text: Tr.tr("Import"), about: Tr.tr("Reads a preset from a file"), run: () => root.eq.load(root.key) }
        ]
    }

    NoteText {
        bad: true
        text: root.eq?.error ?? ""
    }
}
