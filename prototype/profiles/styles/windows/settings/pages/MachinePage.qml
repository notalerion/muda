// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

Page {
    id: root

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

    ErrorLabel {
        page: root
        text: root.hw?.error ?? ""
    }

    Heading {
        page: root
        text: root.tr("Fans")
    }
    ComboRow {
        page: root
        visible: choices.length > 0
        icon: "speed"
        title: root.tr("Fan mode")
        sub: root.hw?.fans.own ? root.tr("Fans and power together") : root.tr("The power mode of the system; the fans follow it")
        choices: root.hw?.fanChoices ?? []
        value: root.mode
        onPicked: v => root.hw.setFanMode(v)
    }
    Expander {
        page: root
        open: true
        icon: "temperature"
        title: root.tr("Temperature and speed")
        sub: (root.hw?.fans.fans.length ?? 0) > 0 ? "" : root.tr("This computer does not tell how fast its fans turn")

        Repeater {
            model: KeyedRows {
                objectProp: "name"
                rows: [...(root.hw?.fans.temps ?? []).map(t => ({ name: root.tr(t.name), value: `${t.degrees} °C` })), ...(root.hw?.fans.fans ?? []).map(f => ({ name: root.hw.fanName(f.name), value: root.tr("%1 rpm").arg(f.rpm) }))]
            }

            InnerRow {
                id: reading

                required property var modelData

                page: root
                title: reading.modelData.name

                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    page: root
                    soft: true
                    text: reading.modelData.value
                }
            }
        }
    }
    Expander {
        id: curveCard

        page: root
        visible: root.curves
        open: root.curveKind !== "automatic"
        icon: "graphic_eq"
        title: root.tr("Fan curve in the mode %1").arg(root.hw?.modeName ?? "")
        sub: root.tr("Automatic again as soon as the desktop ends")

        InnerCombo {
            page: root
            title: root.tr("Curve")
            choices: [{ text: root.tr("Automatic"), value: "automatic" }, { text: root.tr("Cooler"), value: "cooler" }, { text: root.tr("My own"), value: "own" }]
            value: root.curveKind
            onPicked: v => root.hw.setCurveKind(root.mode, v)
        }
        InnerCombo {
            page: root
            visible: root.curveKind !== "automatic" && choices.length > 1
            title: root.tr("Fan")
            choices: (root.hw?.fanNames ?? []).map(f => ({ text: root.hw.fanName(f), value: f }))
            value: root.shownFan
            onPicked: v => root.fan = v
        }
        Item {
            width: curveCard.width
            height: graph.active ? 252 : 0
            visible: graph.active

            Loader {
                id: graph

                y: 16
                x: 16
                width: parent.width - 32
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
                    g.accent = Qt.binding(() => root.kit.accent);
                    g.back = Qt.binding(() => root.kit.cardColor);
                    g.font = Qt.font({ family: root.kit.fontFamily, pixelSize: 11 });
                }

                Connections {
                    function onMoved(points: var): void {
                        root.hw.setCurve(root.mode, root.shownFan, points);
                    }

                    target: graph.item
                }
            }
        }
        InnerRow {
            page: root
            visible: root.curveKind !== "automatic"
            title: root.tr("The grey part is not possible")
            sub: root.tr("There the computer would get too hot")
        }
    }

    Heading {
        page: root
        text: root.tr("Recognised devices")
    }
    Repeater {
        model: root.hw?.drivers ?? []

        LinkRow {
            id: driver

            required property var modelData
            readonly property var d: modelData

            page: root
            arrow: false
            icon: d.level === "generic" ? "computer" : "laptop"
            title: d.name
            sub: d.note

            Label {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                page: root
                soft: true
                text: { const d = driver.d; return d.source === "user" ? root.tr("Yours") : d.tried || d.level === "generic" ? "" : root.tr("Not tried yet"); }
            }
        }
    }
    ComboRow {
        page: root
        visible: choices.length > 0
        icon: "info"
        title: root.tr("The system hides which model this is")
        sub: root.tr("Say it here, and its keys and lights are complete")
        otherText: root.tr("Choose")
        choices: (root.hw?.machine.models ?? []).map(m => ({ text: m.name, value: m.id }))
        onPicked: v => root.hw.useModel(v)
    }

    Heading {
        page: root
        text: root.tr("My device is not here")
    }
    ButtonRow {
        page: root
        icon: "plus"
        title: root.tr("Add my device")
        sub: root.tr("Looks at this computer and writes a file for it")
        button: root.tr("Add")
        ready: !(root.hw?.asking ?? true)
        onPressed: root.hw.addDevice()
    }
    ButtonRow {
        page: root
        icon: "file_check"
        title: root.tr("Check my file")
        sub: root.tr("Says in words what is wrong")
        button: root.tr("Check")
        ready: !(root.hw?.asking ?? true)
        onPressed: root.hw.checkDevice()
    }
    ButtonRow {
        page: root
        icon: "share"
        title: root.tr("Share it")
        sub: root.tr("One file without names or serial numbers, so that others have it too")
        button: root.tr("Share")
        ready: !(root.hw?.asking ?? true)
        onPressed: root.hw.shareDevice()
    }
    Label {
        page: root
        visible: text !== ""
        width: root.width
        wrapMode: Text.Wrap
        soft: root.hw?.answer?.ok !== false
        text: root.hw?.answer?.text ?? ""
    }
    PushButton {
        page: root
        visible: Boolean(root.hw?.answer?.path)
        text: root.tr("Open the file")
        onClicked: root.hw.openFile(root.hw.answer.path)
    }
}
