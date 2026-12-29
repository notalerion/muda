// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// The equaliser of one output device, by PipeWire's name; `sink` "" is the one in use
Expander {
    id: root

    property var eq: null
    property string sink: ""

    readonly property var ways: (root.eq?.outputs ?? []).filter(o => o.sink === root.sink)
    property string chosen: ""
    readonly property string key: root.ways.find(o => o.key === root.chosen)?.key ?? root.ways.find(o => o.active)?.key ?? ""
    readonly property bool able: root.eq?.output(root.key)?.able ?? false
    readonly property bool on: root.eq?.isOn(root.key) ?? false
    readonly property string preset: root.eq?.preset(root.key) ?? ""
    readonly property real lowered: root.eq?.lowering(root.key) ?? 0

    icon: "graphic_eq"
    title: root.page?.tr("Equaliser") ?? ""
    sub: root.able || !root.eq ? root.page?.tr("Shape the sound of this device") ?? "" : root.eq.missing !== "" ? root.eq.problem : root.page?.tr("Not for this device: its channels have no names") ?? ""
    value: root.on ? root.eq.nameOf(root.key) : root.page?.tr("Off") ?? ""
    Component.onCompleted: root.eq?.hold(true)
    Component.onDestruction: root.eq?.hold(false)

    InnerCombo {
        page: root.page
        visible: root.able && root.ways.length > 1
        title: root.page.tr("Connector")
        choices: root.ways.map(o => ({ text: o.name, value: o.key }))
        value: root.key
        onPicked: v => root.chosen = v
    }
    InnerSwitch {
        page: root.page
        visible: root.able
        title: root.page.tr("Use the equaliser")
        sub: root.on && root.lowered > 0 ? root.page.tr("Lowered by %1 dB so that nothing gets louder or distorts").arg(root.lowered) : ""
        on: root.on
        onMoved: on => root.eq.setOn(root.key, on)
    }
    InnerCombo {
        page: root.page
        visible: root.able
        title: root.page.tr("Preset")
        choices: (root.eq?.presets ?? []).map(p => ({ text: p.name, value: p.id }))
        value: root.preset
        otherText: root.page.tr("Custom")
        onPicked: id => root.eq.pick(root.key, id)
    }

    Item {
        width: root.width
        height: 240
        visible: root.able

        Rectangle {
            width: parent.width
            height: 1
            color: root.page?.kit?.dividerColor ?? "#323232"
        }

        Loader {
            id: graph

            anchors { fill: parent; leftMargin: 58; rightMargin: 16; topMargin: 14; bottomMargin: 10 }
            active: root.open && root.able
            sourceComponent: root.eq?.graph ?? null
            onLoaded: {
                const g = item as Item;
                g.gains = Qt.binding(() => root.eq?.gains(root.key) ?? []);
                g.lit = Qt.binding(() => root.on);
                g.accent = Qt.binding(() => root.page.kit.accent);
                g.ink = Qt.binding(() => root.page.kit.fg);
                g.soft = Qt.binding(() => root.page.kit.subfg);
                g.grid = Qt.binding(() => Qt.alpha(root.page.kit.fg, 0.14));
                g.back = Qt.binding(() => root.page.kit.dark ? "#2b2b2b" : "#ffffff");
                g.font = Qt.font({ family: root.page.kit.fontFamily, pixelSize: 11 });
            }

            Connections {
                function onMoved(index: int, gain: real): void {
                    root.eq.setBand(root.key, index, gain);
                }

                target: graph.item
            }
        }
    }

    InnerRow {
        page: root.page
        visible: root.able
        height: 58
        title: root.page.tr("Save as preset")

        Row {
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 8

            Field {
                id: name

                function save(): void {
                    if (root.eq.save(root.key, name.text))
                        name.text = "";
                }

                page: root.page
                width: 160
                hint: root.page.tr("Name")
                input.maximumLength: 40
                onAccepted: name.save()
            }
            PushButton {
                page: root.page
                enabled: name.text.trim() !== ""
                text: root.page.tr("Save")
                onClicked: name.save()
            }
        }
    }
    InnerRow {
        page: root.page
        visible: root.able
        height: 58
        title: root.page.tr("Preset files")
        sub: root.eq?.error || root.eq?.message || ""

        Row {
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 8

            PushButton {
                page: root.page
                visible: root.preset.startsWith("own:")
                text: root.page.tr("Delete")
                onClicked: root.eq.remove(root.preset)
            }
            PushButton {
                page: root.page
                text: root.page.tr("Share")
                onClicked: root.eq.share(root.key)
            }
            PushButton {
                page: root.page
                text: root.page.tr("Import")
                onClicked: root.eq.load(root.key)
            }
        }
    }
}
