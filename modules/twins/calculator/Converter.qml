// SPDX-License-Identifier: GPL-3.0-or-later
// Two values with their units, and the number keys
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../kit"
import "engine.js" as Engine

FocusScope {
    id: root

    property var ui: null
    property string kind: ""
    property int active: 0              // the value being typed in
    property string typed: "0"
    property var chosen: [0, 1]
    property var rates: null            // Rates.qml, for the currencies
    readonly property bool money: kind === "currency"
    readonly property var units: money ? rates?.units ?? [] : Engine.UNITS[kind] ?? []
    readonly property string point: Qt.locale().decimalPoint
    readonly property string other: units.length ? Engine.convertText(kind, chosen[active], chosen[1 - active], typed, money ? units : null) : "0"

    function pretty(text: string): string {
        const m = text.match(/^(-?)(\d+)(.*)$/);
        return m ? m[1] + m[2].replace(/\B(?=(\d{3})+$)/g, Qt.locale().groupSeparator) + m[3].replace(".", root.point) : text;
    }

    function press(key: string): void {
        let t = root.typed;
        if (key === "CE")
            t = "0";
        else if (key === "back")
            t = t.length > 1 && t !== "-0" ? t.slice(0, -1) : "0";
        else if (key === "±")
            t = t[0] === "-" ? t.slice(1) : t === "0" ? t : "-" + t;
        else if (key === ".")
            t = t.includes(".") ? t : t + ".";
        else if (t.replace(/[-.]/g, "").length < 15)
            t = t === "0" ? key : t + key;
        root.typed = t === "-" ? "0" : t;
    }

    // The rates may come after the page is shown
    function start(): void {
        const at = c => Math.max(0, root.units.findIndex(u => u[2] === c));
        if (root.money && root.units.length)
            root.chosen = [at("USD"), at("EUR")];
    }

    onUnitsChanged: start()
    onKindChanged: {
        const first = { "volume-unit": [4, 0], "length": [6, 3], "weight": [7, 10], "temperature": [0, 1], "energy": [4, 2], "area": [6, 2], "speed": [2, 4], "time": [4, 3], "power": [1, 2], "data": [12, 13], "pressure": [0, 1], "angle": [0, 1] };
        root.chosen = first[kind] ?? [0, 1];
        root.start();
        root.typed = "0";
        root.active = 0;
    }

    Keys.onPressed: event => {
        const key = event.key === Qt.Key_Backspace ? "back" : event.key === Qt.Key_Escape || event.key === Qt.Key_Delete ? "CE" : /^[0-9]$/.test(event.text) ? event.text : /^[.,]$/.test(event.text) ? "." : event.text === "-" && root.kind === "temperature" ? "±" : "";
        if (key)
            root.press(key);
        event.accepted = key !== "";
    }

    Repeater {
        model: 2

        Item {
            id: side

            required property int index
            readonly property bool current: root.active === index

            y: index * 92
            width: root.width
            height: 92

            Words {
                x: 14
                y: 4
                width: parent.width - 28
                height: 50
                verticalAlignment: Text.AlignVCenter
                ui: root.ui
                font.pixelSize: 40
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 14
                strong: side.current
                elide: Text.ElideNone
                text: root.pretty(side.current ? root.typed : root.other)

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (side.current)
                            return;
                        root.active = side.index;
                        root.typed = "0";
                    }
                }
            }

            IconButton {
                x: 4
                y: 56
                ui: root.ui
                arrow: true
                text: root.ui.tr(root.units[root.chosen[side.index]]?.[0] ?? "")
                onClicked: {
                    list.side = side.index;
                    list.y = side.y + 56;
                    list.visible = true;
                    unitList.positionViewAtIndex(root.chosen[side.index], ListView.Center);
                }
            }
        }
    }

    Words {
        visible: root.money
        x: 16
        y: 188
        width: parent.width - 32
        ui: root.ui
        color: root.ui.dim
        text: {
            const r = root.rates;
            if (!r)
                return "";
            const u = root.units, a = root.chosen[root.active], b = root.chosen[1 - root.active];
            const pair = u.length ? `1 ${u[a][2]} = ${root.pretty(Engine.convertText("currency", a, b, "1", u).replace(/\.00$/, ""))} ${u[b][2]}` : "";
            const day = r.day ? root.ui.tr("Rates of %1, European Central Bank").arg(new Date(`${r.day}T12:00`).toLocaleDateString(Qt.locale(), Locale.ShortFormat)) : "";
            return [pair, r.busy && !r.day ? root.ui.tr("Fetching the rates…") : r.failed && !r.day ? root.ui.tr("The rates could not be fetched.") : day].filter(t => t).join("\n");
        }
    }

    Words {
        visible: root.money
        x: 16
        y: 222
        ui: root.ui
        color: root.rates?.busy ? root.ui.dim : root.ui.accentColor
        text: root.rates?.busy ? root.ui.tr("Updating…") : root.rates?.failed ? root.ui.tr("No connection. Try again") : root.ui.tr("Update rates")

        MouseArea {
            anchors.fill: parent
            onClicked: root.rates?.fetch()
        }
    }

    Grid {
        id: grid

        readonly property var keys: ["", "CE", "back", "7", "8", "9", "4", "5", "6", "1", "2", "3", root.kind === "temperature" ? "±" : "", "0", "."]

        x: 4
        y: root.money ? 244 : 192
        width: parent.width - 8
        height: parent.height - y - 4
        columns: 3
        spacing: 2

        Repeater {
            model: grid.keys

            Key {
                required property string modelData

                ui: root.ui
                width: (grid.width - 4) / 3
                height: (grid.height - 8) / 5
                opacity: modelData ? 1 : 0
                enabled: modelData !== ""
                number: /^[0-9.±]$/.test(modelData)
                size: number ? 18 : 14
                icon: modelData === "back" ? "backspace" : ""
                text: modelData === "." ? root.point : modelData === "±" ? "+/−" : modelData
                onClicked: root.press(modelData)
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        visible: list.visible
        onClicked: list.visible = false
    }

    Rectangle {
        id: list

        property int side: 0

        visible: false
        x: 4
        width: 220
        height: Math.min(root.units.length * 36 + 8, root.height - y - 4)
        radius: 8
        color: root.ui.menu
        border.color: root.ui.stroke

        ListView {
            id: unitList

            anchors.fill: parent
            anchors.margins: 4
            clip: true
            model: root.units
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: unit

                required property var modelData
                required property int index

                width: ListView.view.width
                height: 36
                radius: 4
                color: unitMouse.containsMouse || root.chosen[list.side] === index ? root.ui.hover : "transparent"

                Rectangle {
                    visible: root.chosen[list.side] === unit.index
                    y: 10
                    width: 3
                    height: 16
                    radius: 1.5
                    color: root.ui.accentColor
                }

                Words {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    size: 14
                    text: root.ui.tr(unit.modelData[0])
                }

                MouseArea {
                    id: unitMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        const next = root.chosen.slice();
                        next[list.side] = unit.index;
                        root.chosen = next;
                        list.visible = false;
                    }
                }
            }
        }
    }
}
