// SPDX-License-Identifier: GPL-3.0-or-later
// Two values with their units, and the number keys
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../kit"
import "engine.js" as Engine
import "kinds.js" as Kinds
import "units.js" as Units

FocusScope {
    id: root

    property var ui: null
    property string kind: ""
    property int active: 0              // the value being typed in
    property string typed: "0"
    property var chosen: [0, 1]
    property var rates: null            // Rates.qml, for the currencies
    readonly property bool money: kind === "currency"
    readonly property var units: money ? rates?.units ?? [] : Units.UNITS[kind] ?? []
    readonly property var keys: Kinds.converterKeys(kind === "temperature")
    readonly property string point: Qt.locale().decimalPoint
    readonly property string other: units.length ? Units.convertText(kind, chosen[active], chosen[1 - active], typed, money ? units : null) : "0"

    function pretty(text: string): string {
        return Engine.grouped(text, root.point, Qt.locale().groupSeparator);
    }

    function press(key: string): void {
        root.typed = Units.typed(root.typed, key);
    }

    // The rates may come after the page is shown
    function start(): void {
        const at = c => Math.max(0, root.units.findIndex(u => u[2] === c));
        if (root.money && root.units.length)
            root.chosen = [at("USD"), at("EUR")];
    }

    onUnitsChanged: start()
    onKindChanged: {
        root.chosen = Units.FIRST_PAIR[kind] ?? [0, 1];
        root.start();
        root.typed = "0";
        root.active = 0;
    }

    Keys.onPressed: event => {
        const typed = event.text === "-" ? "±" : Kinds.keyFor("", event.key, event.text);
        const key = typed === "clear" ? "CE" : root.keys.includes(typed) ? typed : "";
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
            const pair = u.length ? `1 ${u[a][2]} = ${root.pretty(Units.convertText("currency", a, b, "1", u).replace(/\.00$/, ""))} ${u[b][2]}` : "";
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

    KeyGrid {
        x: 4
        y: root.money ? 244 : 192
        width: parent.width - 8
        height: parent.height - y - 4
        columns: 3
        ui: root.ui
        digits: 18
        point: root.point
        keys: root.keys
        onPressed: key => root.press(key)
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

            delegate: ListRow {
                id: unit

                required property var modelData
                required property int index

                width: ListView.view.width
                height: 36
                ui: root.ui
                current: root.chosen[list.side] === index
                onClicked: {
                    root.chosen = root.chosen.map((c, side) => side === list.side ? index : c);
                    list.visible = false;
                }

                Words {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    size: 14
                    text: root.ui.tr(unit.modelData[0])
                }
            }
        }
    }
}
