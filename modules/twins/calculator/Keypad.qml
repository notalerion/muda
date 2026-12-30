// SPDX-License-Identifier: GPL-3.0-or-later
// Display and keys of Standard, Scientific and Programmer
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../kit"
import "engine.js" as Engine

FocusScope {
    id: root

    property var ui: null
    property string mode: "standard"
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
        root.calc.setMode(name);
        root.turn++;
    }

    // Every key passes here: "7", "+", "fn:sqr"
    function press(key: string): void {
        const c = root.calc;
        if (/^[0-9A-F]$/.test(key)) {
            if (parseInt(key, 16) < c.base)
                c.digit(key);
        } else if (key.startsWith("fn:")) {
            c.unary(key.slice(3));
        } else if (key.startsWith("mem:")) {
            c.remember(key.slice(4));
        } else if (key.startsWith("const:")) {
            c.constant(key.slice(6));
        } else {
            const act = ({ ".": () => c.point(), "=": () => c.equals(), "%": () => c.percent(), "CE": () => c.clearEntry(), "C": () => c.reset(), "back": () => c.back(), "±": () => c.negate(), "(": () => c.open(), ")": () => c.close(), "e+": () => c.exponent() })[key];
            if (act)
                act();
            else
                c.binary(key);
        }
        root.turn++;
    }

    Keys.onPressed: event => {
        const ctrl = event.modifiers & Qt.ControlModifier;
        let key = "";
        if (event.modifiers & Qt.AltModifier) {
            const m = { [Qt.Key_1]: "standard", [Qt.Key_2]: "scientific", [Qt.Key_4]: "programmer", [Qt.Key_5]: "date" }[event.key];
            if (m)
                root.modeAsked(m);
            event.accepted = !!m;
            return;
        }
        if (ctrl) {
            if (event.key === Qt.Key_C)
                Quickshell.clipboardText = root.calc.screen(root.point, "");
            else if (event.key === Qt.Key_V) {
                root.calc.paste(Quickshell.clipboardText);
                root.turn++;
            } else if (event.key === Qt.Key_H)
                root.historyAsked();
            else
                key = { [Qt.Key_M]: "mem:store", [Qt.Key_P]: "mem:add", [Qt.Key_Q]: "mem:subtract", [Qt.Key_R]: "mem:recall", [Qt.Key_L]: "mem:clear" }[event.key] ?? "";
        } else {
            const special = { [Qt.Key_Return]: "=", [Qt.Key_Enter]: "=", [Qt.Key_Escape]: "C", [Qt.Key_Delete]: "CE", [Qt.Key_Backspace]: "back", [Qt.Key_F9]: "±" };
            const t = event.text.toUpperCase();
            const signs = { "+": "+", "-": "−", "*": "×", "/": "÷", "=": "=", ".": ".", ",": "." };
            const more = root.mode === "programmer" ? { "%": "mod", "(": "(", ")": ")", "&": "and", "|": "or", "^": "xor", "<": "lsh", ">": "rsh", "~": "fn:not" } :
                root.mode === "scientific" ? { "%": "mod", "(": "(", ")": ")", "^": "^", "!": "fn:fact", "@": "fn:sqrt", "Q": "fn:sqr", "R": "fn:inverse", "P": "const:pi", "S": "fn:sin", "O": "fn:cos", "T": "fn:tan", "L": "fn:log", "N": "fn:ln" } :
                { "%": "%", "@": "fn:sqrt", "Q": "fn:sqr", "R": "fn:inverse" };
            key = special[event.key] ?? (/^[0-9]$/.test(t) || root.mode === "programmer" && /^[A-F]$/.test(t) ? t : signs[t] ?? more[t] ?? "");
        }
        if (key) {
            root.press(key);
            root.pressedKey = key;
            unlight.restart();
            event.accepted = true;
        }
    }

    Timer {
        id: unlight

        interval: 100
        onTriggered: root.pressedKey = ""
    }

    // --- Display. The rows share the height as in Windows: 22, 72, 32 and 308 parts ---
    readonly property bool programmer: mode === "programmer"
    readonly property bool scientific: mode === "scientific"
    readonly property real part: height / (programmer ? 520 : scientific ? 480 : 420)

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
        height: (root.programmer ? 56 : 70) * root.part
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

        visible: root.programmer
        anchors.top: screen.bottom
        width: parent.width

        Repeater {
            model: root.programmer && root.turn >= 0 ? root.calc.values() : []

            Rectangle {
                id: baseRow

                required property var modelData
                readonly property bool current: modelData.base === root.calc.base

                x: 4
                width: root.width - 8
                height: 26 * root.part
                radius: 4
                color: baseMouse.containsMouse ? root.ui.hover : "transparent"

                Rectangle {
                    visible: baseRow.current
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 16
                    radius: 1.5
                    color: root.ui.accentColor
                }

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

                MouseArea {
                    id: baseMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        root.calc.setBase(baseRow.modelData.base);
                        root.turn++;
                    }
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

    Row {
        id: angleRow

        visible: root.scientific
        x: 4
        anchors.top: screen.bottom

        Small {
            width: 56
            text: root.turn >= 0 ? root.calc.angle.toUpperCase() : ""
            onClicked: {
                const all = ["deg", "rad", "grad"];
                root.calc.angle = all[(all.indexOf(root.calc.angle) + 1) % 3];
                root.turn++;
            }
        }
    }

    Row {
        id: memoryRow

        readonly property bool some: root.turn >= 0 && root.calc.memory.length > 0

        x: 4
        anchors.top: root.programmer ? bases.bottom : root.scientific ? angleRow.bottom : screen.bottom
        height: 32 * root.part + 2

        Repeater {
            model: root.programmer ? [["bits", ""], ["mem:store", "MS"], ["list", "M"]] : [["mem:clear", "MC"], ["mem:recall", "MR"], ["mem:add", "M+"], ["mem:subtract", "M−"], ["mem:store", "MS"], ["list", "M"]]

            Small {
                id: memoryKey

                required property var modelData
                readonly property string what: modelData[0]

                anchors.verticalCenter: parent?.verticalCenter
                width: root.programmer && what === "bits" ? (root.width - 8) / 2 : (root.width - 8) / (root.programmer ? 4 : 6)
                text: what === "bits" ? ({ 64: "QWORD", 32: "DWORD", 16: "WORD", 8: "BYTE" })[root.turn >= 0 ? root.calc.bits : 64] : modelData[1]
                enabled: what === "bits" || (["mem:clear", "mem:recall", "list"].includes(what) ? memoryRow.some : !root.broken)
                onClicked: {
                    if (what === "list")
                        root.memoryAsked();
                    else if (what === "bits") {
                        root.calc.setBits(root.calc.bits === 8 ? 64 : root.calc.bits / 2);
                        root.turn++;
                    } else
                        root.press(what);
                }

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

        visible: root.scientific || root.programmer
        x: 4
        anchors.top: memoryRow.bottom

        component Drop: IconButton {
            property var panel: null

            ui: root.ui
            arrow: true
            height: 30
            onClicked: panel.open()
        }

        Drop {
            visible: root.scientific
            text: root.ui.tr("Trigonometry")
            panel: trigonometry
        }

        Drop {
            visible: root.scientific
            text: root.ui.tr("Function")
            panel: functions
        }

        Drop {
            visible: root.programmer
            text: root.ui.tr("Bitwise")
            panel: bitwise
        }
    }

    Panel {
        id: trigonometry

        keys: {
            const names = [["sin", "cos", "tan"], ["sec", "csc", "cot"]];
            const h = root.hyp, s = root.second;
            const fn = n => (s ? "a" : "") + n + (h ? "h" : "");
            const show = n => n + (h ? "h" : "");
            // Windows has the hyperbolic ones of the second row too; they are 1/cosh and so on
            return [{ t: "2", sup: "nd", on: s, act: () => root.second = !s }].concat(names[0].map(n => ({ t: show(n), sup: s ? "-1" : "", key: "fn:" + fn(n) })), [{ t: "hyp", on: h, act: () => root.hyp = !h }], names[1].map(n => ({ t: n, sup: s ? "-1" : "", off: h, key: "fn:" + fn(n) })));
        }
        columns: 4
    }

    Panel {
        id: functions

        columns: 3
        keys: [{ t: "|x|", key: "fn:abs" }, { t: "⌊x⌋", key: "fn:floor" }, { t: "⌈x⌉", key: "fn:ceil" }, { t: "rand", key: "const:rand" }, { t: "→dms", key: "fn:dms" }, { t: "→deg", key: "fn:deg" }]
    }

    Panel {
        id: bitwise

        columns: 2
        keys: [{ t: "AND", key: "and" }, { t: "OR", key: "or" }, { t: "NOT", key: "fn:not" }, { t: "XOR", key: "xor" }]
    }

    component Panel: Rectangle {
        id: panel

        property var keys: []
        property int columns: 4

        function open(): void {
            const was = panel.visible;
            trigonometry.visible = functions.visible = bitwise.visible = false;
            panel.visible = !was;
        }

        z: 5
        visible: false
        x: 4
        anchors.top: menuRow.bottom
        width: columns * 72 + 6
        height: Math.ceil(keys.length / columns) * 42 + 6
        radius: 8
        color: root.ui.menu
        border.color: root.ui.stroke

        Grid {
            x: 4
            y: 4
            columns: panel.columns
            spacing: 2

            Repeater {
                model: panel.visible ? panel.keys : []

                Key {
                    required property var modelData

                    ui: root.ui
                    width: 70
                    height: 40
                    size: 14
                    text: modelData.t
                    sup: modelData.sup ?? ""
                    checked: modelData.on ?? false
                    enabled: !modelData.off
                    onClicked: {
                        if (modelData.act)
                            return modelData.act();
                        root.press(modelData.key);
                        panel.visible = false;
                    }
                }
            }
        }
    }

    MouseArea {
        z: 4
        anchors.fill: parent
        visible: trigonometry.visible || functions.visible || bitwise.visible
        onClicked: trigonometry.visible = functions.visible = bitwise.visible = false
    }

    // --- Keys ---
    function keysForMode(): var {
        if (root.scientific)
            return [
                { t: "2", sup: "nd", key: "2nd", on: root.second }, { t: "π", key: "const:pi" }, { t: "e", key: "const:e" }, { t: "C", key: "C", size: 14 }, { i: "backspace", key: "back" },
                root.second ? { t: "x", serif: true, sup: "3", key: "fn:cube" } : { t: "x", serif: true, sup: "2", key: "fn:sqr" }, { b: "1", t: "⁄x", serif: true, key: "fn:inverse" }, { t: "|x|", key: "fn:abs" }, { t: "exp", key: "e+", size: 14 }, { t: "mod", key: "mod", size: 14 },
                root.second ? { b: "3", t: "√x", serif: true, key: "fn:cbrt" } : { b: "2", t: "√x", serif: true, key: "fn:sqrt" }, { t: "(", key: "(" }, { t: ")", key: ")" }, { t: "n!", key: "fn:fact" }, { i: "divide", key: "÷" },
                root.second ? { b: "y", t: "√x", serif: true, key: "root" } : { t: "x", serif: true, sup: "y", key: "^" }, { n: "7" }, { n: "8" }, { n: "9" }, { i: "multiply", key: "×" },
                root.second ? { t: "2", sup: "x", key: "fn:2^" } : { t: "10", sup: "x", key: "fn:10^" }, { n: "4" }, { n: "5" }, { n: "6" }, { i: "subtract", key: "−" },
                root.second ? { t: "logᵧx", key: "log", size: 14 } : { t: "log", key: "fn:log", size: 14 }, { n: "1" }, { n: "2" }, { n: "3" }, { i: "plus", key: "+" },
                root.second ? { t: "e", sup: "x", key: "fn:e^" } : { t: "ln", key: "fn:ln", size: 14 }, { t: "+/−", key: "±", num: true }, { n: "0" }, { t: root.point, key: ".", num: true }, { i: "equals", key: "=", main: true }
            ];
        if (root.programmer)
            return [
                { n: "A" }, { t: "≪", key: "lsh" }, { t: "≫", key: "rsh" }, { t: "C", key: "C", size: 14 }, { i: "backspace", key: "back" },
                { n: "B" }, { t: "(", key: "(" }, { t: ")", key: ")" }, { t: "%", key: "mod" }, { i: "divide", key: "÷" },
                { n: "C" }, { n: "7" }, { n: "8" }, { n: "9" }, { i: "multiply", key: "×" },
                { n: "D" }, { n: "4" }, { n: "5" }, { n: "6" }, { i: "subtract", key: "−" },
                { n: "E" }, { n: "1" }, { n: "2" }, { n: "3" }, { i: "plus", key: "+" },
                { n: "F" }, { t: "+/−", key: "±", num: true }, { n: "0" }, { t: root.point, key: ".", num: true, off: true }, { i: "equals", key: "=", main: true }
            ];
        return [
            { t: "%", key: "%" }, { t: "CE", key: "CE", size: 14 }, { t: "C", key: "C", size: 14 }, { i: "backspace", key: "back" },
            { b: "1", t: "⁄x", serif: true, key: "fn:inverse" }, { t: "x", serif: true, sup: "2", key: "fn:sqr" }, { b: "2", t: "√x", serif: true, key: "fn:sqrt" }, { i: "divide", key: "÷" },
            { n: "7" }, { n: "8" }, { n: "9" }, { i: "multiply", key: "×" },
            { n: "4" }, { n: "5" }, { n: "6" }, { i: "subtract", key: "−" },
            { n: "1" }, { n: "2" }, { n: "3" }, { i: "plus", key: "+" },
            { t: "+/−", key: "±", num: true }, { n: "0" }, { t: root.point, key: ".", num: true }, { i: "equals", key: "=", main: true }
        ];
    }

    Grid {
        id: keyGrid

        readonly property var layoutKeys: root.keysForMode()
        readonly property int rowCount: layoutKeys.length / columns

        x: 4
        anchors.top: root.scientific || root.programmer ? menuRow.bottom : memoryRow.bottom
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        width: parent.width - 8
        columns: root.mode === "standard" ? 4 : 5
        spacing: 2

        Repeater {
            model: keyGrid.layoutKeys

            Key {
                required property var modelData

                ui: root.ui
                width: (keyGrid.width - 2 * (keyGrid.columns - 1)) / keyGrid.columns
                height: (keyGrid.height - 2 * (keyGrid.rowCount - 1)) / keyGrid.rowCount
                number: !!modelData.n || !!modelData.num
                main: !!modelData.main
                checked: !!modelData.on
                size: modelData.n ? (root.mode === "standard" ? 18 : 16) : modelData.size ?? 16
                text: modelData.n ?? modelData.t ?? ""
                serif: modelData.serif ?? false
                before: modelData.b ?? ""
                sup: modelData.sup ?? ""
                icon: modelData.i ?? ""
                lit: root.pressedKey !== "" && root.pressedKey === (modelData.n ?? modelData.key)
                enabled: {
                    const k = modelData.key ?? modelData.n;
                    if (modelData.off || root.programmer && modelData.n && root.turn >= 0 && parseInt(modelData.n, 16) >= root.calc.base)
                        return false;
                    return !root.broken || !!modelData.n || ["C", "CE", "back", "=", ".", "2nd"].includes(k);
                }
                onClicked: {
                    if (modelData.key === "2nd")
                        root.second = !root.second;
                    else
                        root.press(modelData.n ?? modelData.key);
                }
            }
        }
    }
}
