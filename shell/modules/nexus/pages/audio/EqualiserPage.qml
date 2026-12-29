// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

// The equaliser of every output: on or off, presets, ten bands on the curve that is heard
PageBase {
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
    isSubPage: true
    Component.onCompleted: root.eq?.hold(true)
    Component.onDestruction: root.eq?.hold(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        PickRow {
            first: true
            last: !root.able
            page: root
            icon: /headphone|headset|bluez/i.test(root.key) ? "headphones" : "speaker"
            label: Tr.tr("For")
            choices: (root.eq?.outputs ?? []).map(o => ({ text: o.name, value: o.key }))
            value: root.key
            fallbackText: Tr.tr("No output device found")
            onPicked: value => root.chosen = value
        }

        NoteText {
            text: root.able ? "" : (root.eq?.missing || root.key === "" ? root.eq?.problem ?? "" : Tr.tr("Not for this device: its channels have no names"))
        }

        ToggleRow {
            visible: root.able
            text: Tr.tr("Equaliser")
            subtext: !root.on ? Tr.tr("Off: the sound is not touched") : root.lowered > 0 ? Tr.tr("Lowered by %1 dB so that nothing gets louder or distorts").arg(root.lowered) : Tr.tr("On")
            checked: root.on
            onToggled: root.eq.setOn(root.key, checked)
        }

        ChipRow {
            visible: root.able
            choices: (root.eq?.presets ?? []).map(p => ({ text: p.name, value: p.id }))
            value: root.on ? root.preset : null
            onPicked: id => root.eq.pick(root.key, id)
        }

        ConnectedRect {
            visible: root.able
            last: true
            Layout.fillWidth: true
            implicitHeight: 280

            Loader {
                id: graph

                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                active: root.able
                sourceComponent: root.eq?.graph ?? null
                onLoaded: {
                    const g = item as Item;
                    g.gains = Qt.binding(() => root.eq?.gains(root.key) ?? []);
                    g.lit = Qt.binding(() => root.on);
                    g.accent = Qt.binding(() => Colours.palette.primary);
                    g.ink = Qt.binding(() => Colours.palette.onSurface);
                    g.soft = Qt.binding(() => Colours.palette.outline);
                    g.grid = Qt.binding(() => Colours.palette.outlineVariant);
                    g.back = Qt.binding(() => Colours.palette.surfaceContainer);
                    g.font = Qt.binding(() => Tokens.font.label.small);
                }

                Connections {
                    function onMoved(index: int, gain: real): void {
                        root.eq.setBand(root.key, index, gain);
                    }

                    target: graph.item
                }
            }
        }

        SectionHeader {
            visible: root.able
            text: Tr.tr("Own presets")
        }

        TextFieldRow {
            id: nameRow

            visible: root.able
            first: true
            label: Tr.tr("Save this one as")
            subtext: Tr.tr("Enter saves it")
            placeholderText: Tr.tr("Name")
            maximumLength: 40
            field.onAccepted: {
                if (root.eq.save(root.key, field.text))
                    clear();
            }
        }

        RowButton {
            visible: root.able && root.preset.startsWith("own:")
            icon: "delete"
            text: Tr.tr("Delete %1").arg(root.eq?.nameOf(root.key) ?? "")
            subtext: Tr.tr("The sound stays as it is")
            onClicked: root.eq.remove(root.preset)
        }

        RowButton {
            visible: root.able
            icon: "ios_share"
            text: Tr.tr("Share")
            subtext: root.eq?.message || Tr.tr("Writes it into a file in Documents")
            onClicked: root.eq.share(root.key)
        }

        RowButton {
            visible: root.able
            last: true
            icon: "folder_open"
            text: Tr.tr("Import")
            subtext: Tr.tr("Reads a preset from a file")
            onClicked: root.eq.load(root.key)
        }

        NoteText {
            bad: true
            text: root.eq?.error ?? ""
        }
    }
}
