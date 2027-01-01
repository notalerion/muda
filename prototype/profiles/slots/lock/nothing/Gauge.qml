// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/sddm/glyph/Main.qml
//
// What the lock and the sign-in of this style show alike. Surface.qml gives it the services of the shell, login/nothing
// those of SDDM, over a link to this file. The sign-in has no Quickshell: only Qt in here.
pragma ComponentBehavior: Bound

import QtQuick

FocusScope {
    id: root

    required property var look // bg, s2, s3, mute, grey, fg, accent, red; dot, ui, mono; moving
    property bool shown: true
    property bool grid: true
    property var tr: text => text

    property string title: ""
    property string verb: ""
    property string prompt: ""
    property string time: ""
    property string date: ""
    property int sixtieth: 0
    property string name: ""
    property string keyboard: ""
    property bool keyboardTurns: false
    property var facts: []
    property var lamps: [] // [[text, on]]
    property var power: [] // [{ text, run }]
    property var dial: []
    property int dialIndex: 0
    property Component card: null

    property bool busy: false
    property string error: ""
    property string keyWords: ""
    property bool emptyAllowed: false
    property bool spaceWakes: false
    property bool choosesName: false
    property bool asksName: false
    readonly property string typedName: nameInput.text.trim()

    signal entered(password: string)
    signal nameTurned(by: int)
    signal dialTurned(index: int)
    signal keyboardTurned

    property bool used: false
    readonly property bool hasKeys: pwdInput.activeFocus || nameInput.activeFocus
    readonly property int typed: pwdInput.text.length
    readonly property bool refused: !root.busy && root.error !== ""
    property bool dismissed: false
    readonly property bool hasError: root.refused && !root.dismissed

    property int pickedIndex: -1
    readonly property var picked: root.power[root.pickedIndex] ?? null

    readonly property int marks: 32
    readonly property real dialGap: 22
    property int step: 0
    property real knurl: 0
    property real test: 0
    property real face: 0
    property real wave: 0
    property bool flash: false
    property real needle: root.busy ? 0.94 : Math.max(root.test, Math.min(root.typed / root.marks, 1))
    property real wheel: -root.dialIndex * root.dialGap

    Behavior on needle { enabled: root.step >= 3 && root.look.moving; SpringAnimation { spring: 4; damping: 0.26; epsilon: 0.002 } }
    Behavior on wheel { enabled: root.step >= 3 && root.look.moving; SpringAnimation { spring: 5; damping: 0.35; epsilon: 0.01 } }

    function deg(v: real): real {
        return -84 + 168 * v;
    }

    function powerAngle(index: int): real {
        return 52 + (index - (root.power.length - 1) / 2) * 15;
    }

    function wake(): void {
        if (root.look.moving) {
            ignition.restart();
            return;
        }
        root.knurl = 1;
        root.face = 1;
        root.step = 4;
    }

    function takeFocus(): void {
        (root.asksName && root.typedName === "" ? nameInput : pwdInput).forceActiveFocus();
    }

    function wipe(field: TextInput): void {
        field.clear();
        field.text = " ";
        field.text = "";
    }

    function forget(): void {
        root.wipe(pwdInput);
        root.takeFocus();
    }

    function submit(): void {
        if (root.busy || (root.typed === 0 && !root.emptyAllowed))
            return;
        if (root.asksName && root.typedName === "") {
            root.takeFocus();
            return;
        }
        const password = pwdInput.text;
        root.wipe(pwdInput);
        root.entered(password);
    }

    function turnDial(by: int): void {
        const count = root.dial.length;
        if (count > 1)
            root.dialTurned(((root.dialIndex + by) % count + count) % count);
    }

    function runPicked(): void {
        const chosen = root.picked;
        root.pickedIndex = -1;
        chosen.run();
    }

    // Whether the key was one for the power ring or the wheel
    function steer(key: int): bool {
        const sideways = key === Qt.Key_Right ? 1 : key === Qt.Key_Left ? -1 : 0;
        if (!root.picked) {
            if (key === Qt.Key_Up && root.power.length > 0)
                root.pickedIndex = 0;
            else if (sideways !== 0 && root.dial.length > 1)
                root.turnDial(sideways);
            else
                return false;
            return true;
        }
        if (sideways !== 0)
            root.pickedIndex = Math.max(0, Math.min(root.power.length - 1, root.pickedIndex + sideways));
        else if (key === Qt.Key_Return || key === Qt.Key_Enter)
            root.runPicked();
        else if (key !== Qt.Key_Up) {
            root.pickedIndex = -1;
            return key === Qt.Key_Down || key === Qt.Key_Escape;
        }
        return true;
    }

    onErrorChanged: root.dismissed = false
    onRefusedChanged: {
        if (!root.refused)
            return;
        root.dismissed = false;
        denied.restart();
    }
    onAsksNameChanged: Qt.callLater(root.takeFocus)
    Component.onCompleted: Qt.callLater(root.wake)

    SequentialAnimation {
        id: ignition

        PropertyAction { target: root; properties: "knurl,test,face,step"; value: 0 }
        PauseAnimation { duration: 150 }
        NumberAnimation { target: root; property: "knurl"; to: 1; duration: 700; easing.type: Easing.InOutSine }
        PropertyAction { target: root; property: "step"; value: 1 }
        ParallelAnimation {
            NumberAnimation { target: root; property: "face"; to: 1; duration: 500; easing.type: Easing.OutQuart }
            NumberAnimation { target: root; property: "test"; to: 1; duration: 650; easing.type: Easing.OutCubic }
        }
        PropertyAction { target: root; property: "step"; value: 2 }
        PauseAnimation { duration: 150 }
        NumberAnimation { target: root; property: "test"; to: 0; duration: 600; easing.type: Easing.InOutCubic }
        PropertyAction { target: root; property: "step"; value: 4 }
    }

    SequentialAnimation {
        id: denied

        loops: 3
        PropertyAction { target: root; property: "flash"; value: true }
        PauseAnimation { duration: 110 }
        PropertyAction { target: root; property: "flash"; value: false }
        PauseAnimation { duration: 90 }
    }

    NumberAnimation on wave {
        running: root.visible && root.busy
        from: 0
        to: 1
        duration: 600
        loops: Animation.Infinite
    }

    Rectangle {
        anchors.fill: parent
        color: root.look.bg
    }

    MouseArea {
        property int rolled: 0

        anchors.fill: parent
        onPressed: mouse => {
            root.used = true;
            root.takeFocus();
            mouse.accepted = false;
        }
        onWheel: wheel => {
            const steps = Math.trunc((rolled + wheel.angleDelta.y) / 120);
            rolled += wheel.angleDelta.y - steps * 120;
            if (steps !== 0)
                root.turnDial(-steps);
        }
    }

    Item {
        id: stage

        readonly property real s: Math.max(0.1, Math.min(root.width / 1800, root.height / 1000, Math.max(root.width / 1920, root.height / 1080)))

        width: root.width / stage.s
        height: root.height / stage.s
        scale: stage.s
        transformOrigin: Item.TopLeft
        opacity: root.shown ? 1 : 0

        TextInput {
            id: pwdInput

            // The space that wakes the screen is no part of the password; a second one is
            property real keyAt: 0

            width: 1
            height: 1
            opacity: 0
            focus: true
            enabled: !root.busy
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText

            // Nobody sees this cursor, and each blink draws the whole screen
            onCursorVisibleChanged: {
                if (pwdInput.cursorVisible)
                    pwdInput.cursorVisible = false;
            }
            onTextEdited: {
                root.used = true;
                root.dismissed = true;
            }
            onAccepted: root.submit()

            Keys.onPressed: event => {
                const turns = event.key === Qt.Key_Tab ? 1 : event.key === Qt.Key_Backtab ? -1 : 0;
                if (root.steer(event.key)) {
                    event.accepted = true;
                } else if (event.key === Qt.Key_Space) {
                    event.accepted = root.spaceWakes && root.typed === 0 && Date.now() - pwdInput.keyAt > 5000;
                } else if (event.key === Qt.Key_Escape && event.modifiers === Qt.NoModifier) {
                    root.wipe(pwdInput);
                    event.accepted = true;
                } else if (turns !== 0 && root.choosesName) {
                    if (turns < 0 && root.asksName)
                        nameInput.forceActiveFocus();
                    else
                        root.nameTurned(turns);
                    event.accepted = true;
                }
            }
            Keys.onReleased: pwdInput.keyAt = Date.now()
        }

        Image {
            visible: root.grid
            anchors.fill: parent
            opacity: root.face
            fillMode: Image.Tile
            source: "data:image/svg+xml," + encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><circle cx="16" cy="16" r="1.5" fill="${root.look.s2}"/></svg>`)
        }

        Item {
            x: stage.width / 2
            y: stage.height

            Item {
                rotation: root.wheel

                Repeater {
                    model: root.dial.length > 1 ? 240 : 121

                    Polar {
                        required property int index
                        readonly property real late: root.knurl - ((a + root.wheel) % 360 + 450) % 360 / 180

                        a: -90 + index * 1.5
                        r: 760
                        width: 2.5
                        height: 22
                        visible: late >= 0
                        color: late < 0.06 && root.knurl < 1 ? root.look.fg : root.look.mute
                    }
                }

                Repeater {
                    model: root.dial

                    Arc {
                        required property string modelData
                        required property int index
                        readonly property real away: Math.abs(((a + root.wheel) % 360 + 540) % 360 - 180)

                        r: 712
                        a: index * root.dialGap
                        px: 14
                        text: modelData.length > 56 ? modelData.slice(0, 55) + "…" : modelData
                        color: index === root.dialIndex ? root.look.fg : root.look.grey
                        opacity: root.face * Math.max(0, 1 - away / 80)
                        button: root.dial.length > 1 && opacity > 0.2
                        onHit: root.dialTurned(index)
                    }
                }
            }

            Rectangle {
                x: -2.5
                y: -808
                width: 5
                height: 24
                radius: 2.5
                color: root.look.fg
                opacity: root.knurl
            }

            Arc {
                r: 860
                px: 11
                opacity: root.face
                text: [
                    `esc · ${root.tr("clear")}`,
                    ...(root.dial.length > 1 ? [`←→ · ${root.tr("session")}`] : []),
                    ...(root.choosesName ? [`tab · ${root.tr("user")}`] : []),
                    ...(root.power.length > 0 ? [`↑ · ${root.power.length > 1 ? root.tr("power") : root.power[0].text}`] : []),
                    `enter · ${root.verb}`
                ].join("      ")
            }

            Arc {
                r: 845
                a: -82 + span / 2
                visible: root.step > 0
                text: root.facts.map((f, i) => `0${i + 1} ${f}`).join("    ")
            }

            Arc {
                r: 845
                a: 30
                opacity: root.face
                button: root.keyboardTurns
                text: root.keyboard
                onHit: root.keyboardTurned()
            }

            Repeater {
                model: root.power

                Arc {
                    required property var modelData
                    required property int index

                    r: 845
                    a: root.powerAngle(index)
                    button: true
                    opacity: root.face
                    color: root.pickedIndex === index ? root.look.fg : root.look.grey
                    text: modelData.text
                    onHit: {
                        root.pickedIndex = index;
                        root.runPicked();
                    }
                }
            }

            Polar {
                a: root.powerAngle(Math.max(0, root.pickedIndex))
                r: 885
                width: 4
                height: 16
                radius: 2
                color: root.look.fg
                visible: root.picked !== null
            }

            Repeater {
                model: root.marks

                Polar {
                    required property int index
                    readonly property bool lit: index < Math.round(root.needle * root.marks)
                    readonly property bool dip: root.busy && Math.abs(index - root.wave * root.marks) < 2

                    a: root.deg((index + 0.5) / root.marks)
                    r: 610
                    width: 10
                    height: 36
                    radius: 5
                    visible: root.step >= 1
                    color: root.flash ? root.look.red : lit && !dip ? root.look.fg : root.look.s3

                    Behavior on color { ColorAnimation { duration: 90 } }
                }
            }

            Repeater {
                model: 5

                Small {
                    required property int index
                    readonly property real a: root.deg(index / 4) * Math.PI / 180

                    x: 658 * Math.sin(a) - width / 2
                    y: -658 * Math.cos(a) - height / 2
                    px: 13
                    text: index * root.marks / 4
                    opacity: root.face
                }
            }

            Repeater {
                model: 60

                Polar {
                    required property int index

                    a: root.deg(index / 59)
                    r: 320
                    width: 5
                    height: 5
                    radius: 2.5
                    opacity: root.knurl
                    color: index === root.sixtieth ? root.look.fg : index < root.sixtieth ? root.look.mute : root.look.s2
                }
            }

            Item {
                rotation: root.deg(root.needle + (root.busy ? 0.015 * Math.sin(root.wave * 4 * Math.PI) : 0))
                opacity: root.step >= 1 ? 1 : 0

                Behavior on opacity { NumberAnimation { duration: 200 } }

                Rectangle {
                    x: -2
                    y: -578
                    width: 4
                    height: 230
                    radius: 2
                    color: root.look.fg

                    Rectangle {
                        width: 4
                        height: 44
                        radius: 2
                        color: root.look.accent
                    }
                }
            }

            Rectangle {
                x: -8
                y: -200
                width: 16
                height: 16
                radius: 8
                color: root.look.accent
                opacity: 1 - root.face
            }

            Num {
                x: -width / 2
                y: -262
                opacity: root.face
                text: root.time
                font.pixelSize: 130
            }

            Small {
                x: -width / 2
                y: -128
                text: root.date
                opacity: root.face
            }

            Text {
                x: -width / 2
                y: -102
                width: Math.min(implicitWidth, 420)
                visible: !root.asksName
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.name
                font { family: root.look.ui; pixelSize: 24 }
                color: root.look.fg
                opacity: root.face

                MouseArea {
                    anchors.fill: parent
                    enabled: root.choosesName && !root.busy
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.nameTurned(1)
                }
            }

            TextInput {
                id: nameInput

                x: -width / 2
                y: -102
                width: 420
                visible: root.asksName
                enabled: !root.busy
                clip: true
                opacity: root.face
                horizontalAlignment: TextInput.AlignHCenter
                maximumLength: 256
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                font { family: root.look.ui; pixelSize: 24 }
                color: root.look.fg
                selectionColor: root.look.s3
                selectedTextColor: root.look.fg
                onTextEdited: root.dismissed = true
                onAccepted: root.takeFocus()

                Keys.onPressed: event => {
                    const turns = event.key === Qt.Key_Tab ? 1 : event.key === Qt.Key_Backtab ? -1 : 0;
                    const inText = !root.picked && [Qt.Key_Left, Qt.Key_Right].includes(event.key);
                    if (!inText && root.steer(event.key)) {
                        event.accepted = true;
                    } else if (turns !== 0) {
                        if (turns > 0 && root.typedName !== "")
                            pwdInput.forceActiveFocus();
                        else
                            root.nameTurned(turns);
                        event.accepted = true;
                    }
                }
            }

            Small {
                x: -width / 2
                y: -56
                width: Math.min(implicitWidth, 560)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                opacity: root.face
                color: root.hasError ? root.look.red : root.look.grey
                text: root.busy ? root.tr("checking...")
                    : root.picked ? `enter · ${root.picked.text}      ↓ · ${root.tr("back")}`
                    : root.hasError ? root.error
                    : nameInput.activeFocus ? root.tr("enter user name")
                    : root.typed > 0 ? root.prompt : root.keyWords || root.tr("enter password")
            }
        }

        Column {
            x: 44
            y: 36
            spacing: 6
            opacity: root.face

            Num {
                text: "MUDA"
                font.pixelSize: 34
            }

            Small {
                px: 11
                text: root.title
            }
        }

        Loader {
            x: 44
            y: 112
            enabled: root.shown
            opacity: root.face
            sourceComponent: root.card
        }

        Row {
            anchors { right: parent.right; rightMargin: 44 }
            y: 40
            spacing: 28
            opacity: root.face

            Repeater {
                model: root.lamps

                Row {
                    id: lamp

                    required property var modelData

                    spacing: 10

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8
                        height: 8
                        radius: 4
                        color: lamp.modelData[1] ? root.look.fg : root.look.s3
                    }

                    Small {
                        px: 11
                        text: lamp.modelData[0]
                        color: lamp.modelData[1] ? root.look.fg : root.look.grey
                    }
                }
            }
        }
    }

    component Small: Text {
        property real px: 12

        textFormat: Text.PlainText
        font { family: root.look.mono; pixelSize: Math.max(px, 10 / stage.s); letterSpacing: px * 0.14; capitalization: Font.AllUppercase }
        color: root.look.grey
    }

    component Num: Text {
        textFormat: Text.PlainText
        font { family: root.look.dot; weight: Font.Black; variableAxes: ({ "ROND": 100, "wght": 900 }) }
        topPadding: -0.175 * font.pixelSize
        bottomPadding: topPadding
        color: root.look.fg
    }

    component Polar: Rectangle {
        property real a
        property real r

        x: r * Math.sin(a * Math.PI / 180) - width / 2
        y: -r * Math.cos(a * Math.PI / 180) - height / 2
        rotation: a
    }

    component Arc: Item {
        id: arc

        property string text
        property real r
        property real a: 0
        property real px: 12
        property color color: root.look.grey
        property bool button: false
        property int over: 0
        readonly property real size: Math.max(arc.px, 10 / stage.s)
        readonly property real advance: metrics.advanceWidth + arc.size * 0.14
        readonly property real span: arc.text.length * arc.advance / arc.r * 180 / Math.PI

        signal hit

        TextMetrics {
            id: metrics

            text: "M"
            font { family: root.look.mono; pixelSize: arc.size }
        }

        Repeater {
            model: Array.from(arc.text.toUpperCase())

            Text {
                id: letter

                required property string modelData
                required property int index
                readonly property real b: arc.a + (index + 0.5 - arc.text.length / 2) * arc.advance / arc.r * 180 / Math.PI

                x: arc.r * Math.sin(letter.b * Math.PI / 180) - width / 2
                y: -arc.r * Math.cos(letter.b * Math.PI / 180) - height / 2
                rotation: letter.b
                textFormat: Text.PlainText
                text: letter.modelData
                font { family: root.look.mono; pixelSize: arc.size }
                color: arc.button && arc.over > 0 ? root.look.fg : arc.color

                MouseArea {
                    x: (parent.width - arc.advance) / 2
                    y: -8
                    width: arc.advance
                    height: parent.height + 16
                    enabled: arc.button
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onContainsMouseChanged: arc.over += containsMouse ? 1 : -1
                    onClicked: arc.hit()
                }
            }
        }
    }
}
