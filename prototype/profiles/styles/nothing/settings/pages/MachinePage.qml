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
    readonly property string mode: root.hw?.fans.mode ?? ""
    readonly property bool curves: root.hw?.fans.curves.includes(root.mode) ?? false
    readonly property string curveKind: root.curves ? root.hw.curveKind(root.mode) : ""
    property string fan: ""
    readonly property string shownFan: root.hw?.fanNames.includes(root.fan) ? root.fan : (root.hw?.fanNames[0] ?? "cpu")
    property var watched: null

    onHwChanged: watch()
    Component.onCompleted: watch()
    Component.onDestruction: root.watched?.watch(false)

    // Speeds are read only while this page is there
    function watch(): void {
        if (root.watched === root.hw)
            return;
        root.watched?.watch(false);
        root.watched = root.hw;
        root.watched?.watch(true);
    }

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    Note {
        bad: true
        text: root.hw?.error ?? ""
    }

    Group {
        kit: root.kit
        title: root.tr("Fans")

        Choice {
            kit: root.kit
            visible: choices.length > 0
            title: root.tr("Mode")
            sub: root.hw?.fans.own ? root.tr("Fans and power together") : root.tr("The power mode of the system; the fans follow it")
            choices: (root.hw?.fans.modes ?? []).map(m => ({ text: root.hw.modeNames[m], value: m }))
            value: root.mode
            onPicked: v => root.hw.setFanMode(v)
        }

        Repeater {
            model: [...(root.hw?.fans.temps ?? []).map(t => ({ name: root.tr(t.name), value: `${t.degrees} °C` })), ...(root.hw?.fans.fans ?? []).map(f => ({ name: root.hw.fanName(f.name), value: root.tr("%1 rpm").arg(f.rpm) }))]

            Line {
                required property var modelData

                kit: root.kit
                height: 44
                title: modelData.name
                value: modelData.value
            }
        }

        Line {
            kit: root.kit
            visible: (root.hw?.fans.fans.length ?? 0) === 0
            title: root.tr("This computer does not tell how fast its fans turn")
        }

        Choice {
            kit: root.kit
            visible: root.curves
            title: root.tr("Curve in the mode %1").arg(root.hw?.modeName ?? "")
            sub: root.tr("Automatic again as soon as the desktop ends")
            choices: [{ text: root.tr("Automatic"), value: "automatic" }, { text: root.tr("Cooler"), value: "cooler" }, { text: root.tr("My own"), value: "own" }]
            value: root.curveKind
            onPicked: v => root.hw.setCurveKind(root.mode, v)
        }

        Choice {
            kit: root.kit
            visible: root.curves && root.curveKind !== "automatic" && choices.length > 1
            title: root.tr("Fan")
            choices: (root.hw?.fanNames ?? []).map(f => ({ text: root.hw.fanName(f), value: f }))
            value: root.shownFan
            onPicked: v => root.fan = v
        }

        Loader {
            id: graph

            x: 18
            width: parent.width - 36
            height: active ? 220 : 0
            active: root.curves && root.curveKind !== "automatic"
            visible: active
            sourceComponent: root.hw?.fanCurve ?? null
            onLoaded: {
                const g = item as Item;
                g.points = Qt.binding(() => root.curves ? root.hw.curve(root.mode, root.shownFan) : []);
                g.ink = Qt.binding(() => root.kit.fg);
                g.soft = Qt.binding(() => root.kit.subfg);
                g.grid = Qt.binding(() => Qt.alpha(root.kit.subfg, 0.25));
                g.accent = Qt.binding(() => root.kit.fg);
                g.back = Qt.binding(() => root.kit.cardColor);
                g.font = Qt.font({ family: root.kit.monoFont, pixelSize: 11 });
            }

            Connections {
                function onMoved(points: var): void {
                    root.hw.setCurve(root.mode, root.shownFan, points);
                }

                target: graph.item
            }
        }
    }

    Note {
        text: root.curves && root.curveKind !== "automatic" ? root.tr("The grey part is not possible: there the computer would get too hot.") : ""
    }

    Group {
        kit: root.kit
        title: root.tr("Recognised devices")

        Repeater {
            model: root.hw?.drivers ?? []

            Line {
                required property var modelData
                readonly property var d: modelData

                kit: root.kit
                title: d.name
                sub: d.note
                value: d.source === "user" ? root.tr("Yours") : d.tried || d.level === "generic" ? "" : root.tr("Not tried yet")
            }
        }

        Choice {
            kit: root.kit
            visible: choices.length > 0
            title: root.tr("The system hides which model this is")
            sub: root.tr("Say it here, and its keys and lights are complete")
            otherText: root.tr("Choose")
            choices: (root.hw?.machine.models ?? []).map(m => ({ text: m.name, value: m.id }))
            onPicked: v => root.hw.useModel(v)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("My device is not here")

        Line {
            kit: root.kit
            title: root.tr("Add it")
            sub: root.tr("Looks at this computer and writes a file for it")
            actions: [{ text: root.tr("Add"), off: root.hw?.asking ?? true, run: () => root.hw.addDevice() }]
        }

        Line {
            kit: root.kit
            title: root.tr("Check my file")
            sub: root.tr("Says in words what is wrong")
            actions: [{ text: root.tr("Check"), off: root.hw?.asking ?? true, run: () => root.hw.checkDevice() }]
        }

        Line {
            kit: root.kit
            title: root.tr("Share it")
            sub: root.tr("One file without names or serial numbers")
            actions: [
                ...(root.hw?.answer?.path ? [{ text: root.tr("Open the file"), run: () => root.hw.openFile(root.hw.answer.path) }] : []),
                { text: root.tr("Share"), off: root.hw?.asking ?? true, run: () => root.hw.shareDevice() }
            ]
        }
    }

    Note {
        bad: root.hw?.answer?.ok === false
        text: root.hw?.answer?.text ?? ""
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
