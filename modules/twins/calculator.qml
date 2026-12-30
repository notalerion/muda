//@ pragma AppId muda-calculator
//@ pragma ShellId muda-calculator
// SPDX-License-Identifier: GPL-3.0-or-later
// Calculator of Windows 11. Places and sizes from a capture at 100 % (322x502) and from the
// layout files of microsoft/calculator (MIT); the sums are calculator/engine.js.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "kit"
import "calculator"

ShellRoot {
    IpcHandler {
        target: "twin"

        function mode(name: string): void {
            window.setMode(name);
        }
    }

    Frame {
        id: window

        readonly property var modes: [
            { group: tr("Calculator") },
            { id: "standard", text: tr("Standard") }, { id: "scientific", text: tr("Scientific") }, { id: "graphing", text: tr("Graphing") }, { id: "programmer", text: tr("Programmer") }, { id: "date", text: tr("Date calculation") },
            { group: tr("Converter") },
            { id: "currency", text: tr("Currency") }, { id: "volume-unit", text: tr("Volume") }, { id: "length", text: tr("Length") }, { id: "weight", text: tr("Weight and mass") }, { id: "temperature", text: tr("Temperature") },
            { id: "energy", text: tr("Energy") }, { id: "area", text: tr("Area") }, { id: "speed", text: tr("Speed") }, { id: "time", text: tr("Time") }, { id: "power", text: tr("Power") },
            { id: "data", text: tr("Data") }, { id: "pressure", text: tr("Pressure") }, { id: "angle", text: tr("Angle") }
        ]
        property string mode: "standard"
        property bool pinned: false
        readonly property bool keypad: ["standard", "scientific", "programmer"].includes(mode)

        function setMode(name: string): void {
            window.mode = name;
            if (window.keypad)
                keys.setMode(name);
            nav.shown = false;
        }

        name: tr("Calculator")
        iconName: "accessories-calculator"
        implicitWidth: 320
        implicitHeight: 500
        minimumSize: Qt.size(320, 470)

        // --- Row with the mode, 36 px ---
        IconButton {
            x: 4
            y: 8
            z: 3
            ui: window
            iconName: "menu"
            onClicked: nav.shown = !nav.shown
        }

        Words {
            id: heading

            x: 48
            y: 9
            ui: window
            size: 20
            strong: true
            text: window.modes.find(m => m.id === window.mode)?.text ?? ""
        }

        IconButton {
            x: heading.x + heading.implicitWidth + 4
            y: 8
            visible: window.mode === "standard"
            ui: window
            checked: window.pinned
            iconName: window.pinned ? "exit-on-top" : "on-top"
            hint: window.pinned ? window.tr("Back to full view") : window.tr("Keep on top")
            onClicked: {
                window.pinned = !window.pinned;
                Quickshell.execDetached(["hyprctl", "eval", `hl.dispatch(hl.dsp.window.pin({ action = '${window.pinned ? "on" : "off"}' }))`]);
            }
        }

        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: 4
            y: 8
            visible: window.keypad && window.mode !== "programmer" && !side.visible
            ui: window
            iconName: "history"
            hint: window.tr("History")
            onClicked: sheet.page = sheet.page === "history" ? "" : "history"
        }

        Keypad {
            id: keys

            visible: window.keypad
            ui: window
            y: 44
            width: parent.width - (side.visible ? side.width : 0)
            height: parent.height - y
            focus: true
            onMemoryAsked: sheet.page = sheet.page === "memory" ? "" : "memory"
            onModeAsked: name => window.setMode(name)
            onHistoryAsked: sheet.page = sheet.page === "history" ? "" : "history"
        }

        Loader {
            y: 44
            width: parent.width
            height: parent.height - y
            active: !window.keypad
            sourceComponent: window.mode === "date" ? dates : window.mode === "graphing" ? graph : units
            onLoaded: item.forceActiveFocus()
        }

        Component {
            id: units

            Converter {
                ui: window
                kind: window.mode
                rates: ratesLoader.item
            }
        }

        Loader {
            id: ratesLoader

            active: window.mode === "currency"
            sourceComponent: Rates {
                wanted: window.mode === "currency"
            }
        }

        Component {
            id: graph

            Graph {
                ui: window
            }
        }

        Component {
            id: dates

            Dates {
                ui: window
            }
        }

        // --- History and memory: beside the keys in a wide window, else over them ---
        Loader {
            id: side

            active: window.keypad && parent.width >= 560
            visible: active
            anchors.right: parent.right
            y: 0
            width: Math.min(320, parent.width * 0.4)
            height: parent.height
            sourceComponent: Records {
                ui: window
                pad: keys
                tabs: true
            }
        }

        MouseArea {
            anchors.fill: parent
            visible: sheet.page !== "" && !side.visible
            onClicked: sheet.page = ""
        }

        Rectangle {
            id: sheet

            property string page: ""

            visible: window.keypad && page !== "" && !side.visible
            width: parent.width
            y: Math.round(parent.height * 0.38)
            height: parent.height - y + 8
            radius: 8
            color: window.menu
            border.color: window.stroke

            Loader {
                anchors.fill: parent
                anchors.bottomMargin: 8
                active: sheet.visible
                sourceComponent: Records {
                    ui: window
                    pad: keys
                    page: sheet.page || "history"
                    onPicked: sheet.page = ""
                }
            }
        }

        // --- Menu of the modes, 256 px ---
        MouseArea {
            anchors.fill: parent
            visible: nav.shown
            z: 2
            onClicked: nav.shown = false
        }

        Rectangle {
            id: nav

            property bool shown: false

            z: 2
            x: shown ? 0 : -width
            visible: x > -width
            width: 256
            height: parent.height
            topRightRadius: 8
            bottomRightRadius: 8
            color: window.menu
            border.color: window.stroke

            Behavior on x {
                NumberAnimation {
                    duration: 160
                    easing.type: Easing.OutCubic
                }
            }

            ListView {
                anchors.fill: parent
                anchors.topMargin: 44
                clip: true
                model: nav.visible ? window.modes : []
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: entry

                    required property var modelData
                    readonly property bool current: modelData.id === window.mode

                    width: nav.width
                    height: 40

                    Words {
                        visible: !!entry.modelData.group
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        ui: window
                        size: 14
                        strong: true
                        text: entry.modelData.group ?? ""
                    }

                    Rectangle {
                        visible: !entry.modelData.group
                        x: 4
                        y: 2
                        width: parent.width - 8
                        height: 36
                        radius: 4
                        color: entryMouse.containsMouse || entry.current ? window.hover : "transparent"

                        Rectangle {
                            visible: entry.current
                            y: 10
                            width: 3
                            height: 16
                            radius: 1.5
                            color: window.accentColor
                        }

                        Icon {
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            size: 16
                            name: entry.modelData.id ?? ""
                            color: window.text
                        }

                        Words {
                            x: 44
                            anchors.verticalCenter: parent.verticalCenter
                            ui: window
                            size: 14
                            text: entry.modelData.text ?? ""
                        }

                        MouseArea {
                            id: entryMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: window.setMode(entry.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
