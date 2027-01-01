// SPDX-License-Identifier: GPL-3.0-or-later
// Display and keys of Standard, Scientific and Programmer
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../kit"
import "engine.js" as Engine
import "kinds.js" as Kinds

FocusScope {
    id: root

    property var ui: null
    property string mode: "standard"
    readonly property var pad: Kinds.PADS[mode]
    property var calc: new Engine.Calculator()
    property int turn: 0            // counts changes of calc, which is plain JavaScript
    property bool second: false
    property bool hyp: false
    property string pressedKey: ""
    readonly property string point: Qt.locale().decimalPoint
    readonly property string group: Qt.locale().groupSeparator
    readonly property bool broken: turn >= 0 && calc.error !== ""
    signal memoryAsked
    signal historyAsked
    signal modeAsked(name: string)

    function setMode(name: string): void {
        root.mode = name;
        root.second = root.hyp = false;
        panel.shown = "";
        root.calc.setMode(name);
        root.turn++;
    }

    function press(key: string): void {
        if (key === "2nd")
            root.second = !root.second;
        else if (key === "hyp")
            root.hyp = !root.hyp;
        else if (key === "list")
            root.memoryAsked();
        else {
            root.calc.press(key);
            root.turn++;
        }
    }

    function can(key: string): bool {
        return key === "2nd" || root.turn >= 0 && root.calc.can(key);
    }

    Keys.onPressed: event => {
        if (event.modifiers & Qt.AltModifier) {
            const kind = Kinds.KINDS.find(k => k.alt === event.key);
            if (kind)
                root.modeAsked(kind.id);
            event.accepted = !!kind;
            return;
        }
        const ctrl = event.modifiers & Qt.ControlModifier;
        const key = ctrl ? Kinds.WITH_CONTROL[event.key] : Kinds.keyFor(root.mode, event.key, event.text);
        if (key) {
            root.press(key);
            root.pressedKey = key;
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_C) {
            Quickshell.clipboardText = root.calc.screen(root.point, "");
        } else if (ctrl && event.key === Qt.Key_V) {
            root.calc.paste(Quickshell.clipboardText);
            root.turn++;
        } else if (ctrl && event.key === Qt.Key_H) {
            root.historyAsked();
        }
    }
    Keys.onReleased: event => {
        if (!event.isAutoRepeat)
            root.pressedKey = "";
    }
    onActiveFocusChanged: if (!activeFocus) pressedKey = ""

    // --- Display. The rows share the height as in Windows: 22, 72, 32 and 308 parts ---
    readonly property real part: height / pad.wholeParts

    Words {
        id: lineText

        anchors.right: parent.right
        anchors.rightMargin: 14
        width: Math.min(implicitWidth, parent.width - 28)
        height: Math.max(18, 22 * root.part)
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideLeft
        ui: root.ui
        size: 14
        color: root.ui.dim
        text: root.turn >= 0 ? root.calc.line(root.point, root.group) : ""
    }

    Words {
        id: screen

        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.top: lineText.bottom
        width: parent.width - 24
        height: root.pad.numberParts * root.part
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        ui: root.ui
        strong: true
        font.pixelSize: root.broken ? 24 : Math.min(72, Math.max(46, height * 0.7))
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 12
        elide: Text.ElideNone
        renderType: Text.QtRendering
        text: root.turn >= 0 ? root.calc.screen(root.point, root.group) : ""
    }

    // --- Programmer: the value in four bases ---
    Column {
        id: bases

        visible: root.pad.bases ?? false
        anchors.top: screen.bottom
        width: parent.width

        Repeater {
            model: root.pad.bases && root.turn >= 0 ? root.calc.values() : []

            ListRow {
                id: baseRow

                required property var modelData

                x: 4
                width: root.width - 8
                height: 26 * root.part
                ui: root.ui
                current: modelData.base === root.calc.base
                filled: false
                onClicked: root.press(`base:${modelData.base}`)

                Words {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    strong: baseRow.current
                    text: ({ 16: "HEX", 10: "DEC", 8: "OCT", 2: "BIN" })[baseRow.modelData.base]
                }

                Words {
                    x: 60
                    width: parent.width - 70
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    elide: Text.ElideLeft
                    text: baseRow.modelData.text
                }
            }
        }
    }

    // --- Small rows: angle, memory, functions ---
    component Small: Key {
        ui: root.ui
        flat: true
        size: 12
        height: 30
    }

    Small {
        id: angleKey

        visible: root.pad.angle ?? false
        x: 4
        anchors.top: screen.bottom
        width: 56
        text: root.turn >= 0 ? root.calc.angle.toUpperCase() : ""
        onClicked: root.press("angle")
    }

    Row {
        id: memoryRow

        readonly property real share: (root.width - 8) / root.pad.memory.reduce((all, key) => all + key[1], 0)

        x: 4
        anchors.top: bases.visible ? bases.bottom : angleKey.visible ? angleKey.bottom : screen.bottom
        height: 32 * root.part + 2

        Repeater {
            model: root.pad.memory

            Small {
                id: memoryKey

                required property var modelData
                readonly property string what: modelData[0]

                anchors.verticalCenter: parent?.verticalCenter
                width: memoryRow.share * modelData[1]
                text: what === "bits" ? ({ 64: "QWORD", 32: "DWORD", 16: "WORD", 8: "BYTE" })[root.turn >= 0 ? root.calc.bits : 64] : Kinds.faceOf(what).t
                enabled: root.can(what)
                onClicked: root.press(what)

                Icon {
                    visible: memoryKey.what === "list"
                    x: parent.width / 2 + 8
                    anchors.verticalCenter: parent.verticalCenter
                    size: 8
                    name: "chevron-down"
                    color: memoryKey.ink
                }
            }
        }
    }

    Row {
        id: menuRow

        x: 4
        anchors.top: memoryRow.bottom

        Repeater {
            model: root.pad.drops

            IconButton {
                required property string modelData

                ui: root.ui
                arrow: true
                height: 30
                text: root.ui.tr(modelData)
                onClicked: panel.shown = panel.shown === modelData ? "" : modelData
            }
        }
    }

    MouseArea {
        z: 4
        anchors.fill: parent
        visible: panel.visible
        onClicked: panel.shown = ""
    }

    Rectangle {
        id: panel

        property string shown: ""
        readonly property var content: Kinds.PANELS[shown] ?? { columns: 1, keys: () => [] }

        z: 5
        visible: root.pad.drops.includes(shown)
        x: 4
        anchors.top: menuRow.bottom
        width: panelKeys.width + 8
        height: panelKeys.height + 8
        radius: 8
        color: root.ui.menu
        border.color: root.ui.stroke

        KeyGrid {
            id: panelKeys

            x: 4
            y: 4
            width: columns * 72 - 2
            height: rowCount * 42 - 2
            columns: panel.content.columns
            ui: root.ui
            size: 14
            keys: panel.content.keys(root.second, root.hyp)
            held: [root.second ? "2nd" : "", root.hyp ? "hyp" : ""]
            can: key => !panel.content.off?.(root.hyp).includes(key)
            onPressed: key => {
                root.press(key);
                if (key !== "2nd" && key !== "hyp")
                    panel.shown = "";
            }
        }
    }

    KeyGrid {
        x: 4
        anchors.top: root.pad.drops.length ? menuRow.bottom : memoryRow.bottom
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        width: parent.width - 8
        columns: root.pad.columns
        ui: root.ui
        digits: root.pad.digits
        point: root.point
        lit: root.pressedKey
        keys: Kinds.keysOf(root.pad.layout, root.second)
        held: [root.second ? "2nd" : ""]
        can: root.can
        onPressed: key => root.press(key)
    }
}
