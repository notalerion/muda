// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// The equaliser of every output: like Nothing X, a few names first, then the curve in dots
Group {
    id: root

    property var eq: null
    property string chosen: ""
    readonly property string key: root.eq?.output(root.chosen) ? root.chosen : (root.eq?.current ?? "")
    readonly property bool able: root.eq?.output(root.key)?.able ?? false
    readonly property bool on: root.eq?.isOn(root.key) ?? false
    readonly property string preset: root.eq?.preset(root.key) ?? ""
    readonly property real lowered: root.eq?.lowering(root.key) ?? 0

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    title: root.tr("Equaliser")
    Component.onCompleted: root.eq?.hold(true)
    Component.onDestruction: root.eq?.hold(false)

    Choice {
        kit: root.kit
        visible: choices.length > 1
        title: root.tr("For")
        choices: (root.eq?.outputs ?? []).map(o => ({ text: o.name, value: o.key }))
        value: root.key
        onPicked: v => root.chosen = v
    }
    Line {
        kit: root.kit
        visible: !root.able
        title: root.tr("No equaliser here")
        sub: root.eq?.missing || root.key === "" ? root.eq?.problem ?? "" : root.tr("Not for this device: its channels have no names")
    }
    Toggle {
        kit: root.kit
        visible: root.able
        title: root.tr("Equaliser")
        sub: root.on && root.lowered > 0 ? root.tr("Lowered by %1 dB so that nothing gets louder or distorts").arg(root.lowered) : ""
        on: root.on
        onMoved: on => root.eq.setOn(root.key, on)
    }

    Flow {
        x: 18
        width: parent.width - 36
        visible: root.able
        topPadding: 6
        bottomPadding: 10
        spacing: 8

        Repeater {
            model: root.eq?.presets ?? []

            Rectangle {
                id: chip

                required property var modelData
                readonly property bool lit: root.on && root.preset === chip.modelData.id

                width: word.implicitWidth + 28
                height: 32
                radius: 16
                color: chip.lit ? root.kit.switchOnBg : chipArea.containsMouse ? root.kit.cardPressed : "transparent"
                border.width: chip.lit ? 0 : 1
                border.color: root.kit.cardBorderColor

                Text {
                    id: word

                    anchors.centerIn: parent
                    text: chip.modelData.name
                    textFormat: Text.PlainText
                    color: chip.lit ? root.kit.ink : root.kit.fg
                    font.family: root.kit.fontFamily
                    font.pixelSize: 13
                }

                MouseArea {
                    id: chipArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.eq.pick(root.key, chip.modelData.id)
                }
            }
        }
    }

    Loader {
        id: graph

        x: 18
        width: parent.width - 36
        height: root.able ? 220 : 0
        active: root.able
        sourceComponent: root.eq?.graph ?? null
        onLoaded: {
            const g = item as Item;
            g.dotted = true;
            g.thickness = 4;
            g.gains = Qt.binding(() => root.eq?.gains(root.key) ?? []);
            g.lit = Qt.binding(() => root.on);
            g.accent = Qt.binding(() => root.kit.fg);
            g.ink = Qt.binding(() => root.kit.fg);
            g.soft = Qt.binding(() => root.kit.subfg);
            g.grid = Qt.binding(() => root.kit.mutedFg);
            g.back = Qt.binding(() => root.kit.cardColor);
            g.font = Qt.font({ family: root.kit.monoFont, pixelSize: 11 });
        }

        Connections {
            function onMoved(index: int, gain: real): void {
                root.eq.setBand(root.key, index, gain);
            }

            target: graph.item
        }
    }

    Entry {
        id: name

        kit: root.kit
        visible: root.able
        title: root.tr("Save as preset: name, then Enter")
        hint: root.tr("Name")
        input.maximumLength: 40
        onAccepted: {
            if (root.eq.save(root.key, name.text))
                name.text = "";
        }
    }
    Line {
        kit: root.kit
        visible: root.able
        title: root.tr("Preset files")
        bad: Boolean(root.eq?.error)
        sub: root.eq?.error || root.eq?.message || root.tr("To pass one on, or to use one from somebody else")
        actions: [
            ...(root.preset.startsWith("own:") ? [{ text: root.tr("Delete"), run: () => root.eq.remove(root.preset) }] : []),
            { text: root.tr("Share"), run: () => root.eq.share(root.key) },
            { text: root.tr("Import"), run: () => root.eq.load(root.key) }
        ]
    }
}
