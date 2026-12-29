// SPDX-License-Identifier: GPL-3.0-or-later
//
// Nothing/Glyph SDDM Qt 6 login screen for muda.
// Visual concept (camera-dial session wheel, 32-glyph tachometer, staged
// power-on self-test) adapted from upstream/glyph-rice/config/sddm/glyph (GPL-3.0),
// rewritten for responsive landscape + portrait geometry, minute-aligned idle
// clock, and guarded SDDM Qt 6 bindings.
pragma ComponentBehavior: Bound

import QtQuick

Rectangle {
    id: root

    width: 1920
    height: 1080
    color: root.bg

    function tr(text: string): string {
        return text;
    }

    // ---- Theme configuration helpers (supports SDDM ThemeConfig.boolValue and plain maps) ----
    function cfgBool(key: string, fallback: bool): bool {
        // qmllint disable unqualified
        if (typeof config === "undefined" || config === null)
            return fallback;
        if (typeof config.boolValue === "function")
            return Boolean(config.boolValue(key));
        const val = config[key];
        // qmllint enable unqualified
        if (val === undefined || val === null || val === "")
            return fallback;
        return val === true || String(val).toLowerCase() === "true" || String(val) === "1";
    }

    readonly property bool lightMode: root.cfgBool("light", false)
    readonly property bool clock24: root.cfgBool("clock24", true)
    readonly property bool showGrid: root.cfgBool("grid", true)
    readonly property bool showSeconds: root.cfgBool("showSeconds", false)
    readonly property bool animateStartup: root.cfgBool("animateStartup", true)

    // ---- Nothing monochrome ramp + signature red (matches styles/nothing/GlyphPalette.qml) ----
    readonly property color bg: root.lightMode ? "#e9e9e9" : "#000000"
    readonly property color s2: root.lightMode ? "#f1f1f1" : "#1a1a1a"
    readonly property color s3: root.lightMode ? "#d9d9d9" : "#2a2a2a"
    readonly property color mute: root.lightMode ? "#b8b8b8" : "#4a4a4a"
    readonly property color grey: root.lightMode ? "#6e6e6e" : "#8c8c8c"
    readonly property color fg: root.lightMode ? "#0b0b0b" : "#f2f2f2"
    readonly property color red: "#d71921"

    // ---- Responsive layout metrics (landscape & rotated portrait without fixed 1920x1080 scaling) ----
    readonly property real effW: Math.max(320, root.width > 0 ? root.width : 1280)
    readonly property real effH: Math.max(360, root.height > 0 ? root.height : 800)
    readonly property bool portrait: root.effW < root.effH
    readonly property real topPad: Math.max(18, Math.round(Math.min(root.effW, root.effH) * 0.03))
    readonly property real sidePad: Math.max(20, Math.round(root.effW * 0.025))
    readonly property real dialR: Math.max(
        140,
        Math.min(
            root.effW / 2.44,
            (root.effH - (root.portrait ? Math.max(220, root.effH * 0.34) : 96)) / 1.22
        )
    )
    readonly property real k: root.dialR / 760.0

    // ---- Bundled SIL OFL fonts (loaded when copied into fonts/, clean fallback otherwise) ----
    FontLoader {
        id: dotoLoader
        source: Qt.resolvedUrl("fonts/Doto[ROND,wght].ttf")
    }
    FontLoader {
        id: groteskLoader
        source: Qt.resolvedUrl("fonts/SpaceGrotesk-Regular.otf")
    }
    FontLoader {
        id: monoLoader
        source: Qt.resolvedUrl("fonts/SpaceMono-Regular.ttf")
    }

    readonly property string fontDot: dotoLoader.status === FontLoader.Ready ? dotoLoader.name : (monoLoader.status === FontLoader.Ready ? monoLoader.name : "Space Mono")
    readonly property string fontUi: groteskLoader.status === FontLoader.Ready ? groteskLoader.name : "Space Grotesk"
    readonly property string fontMono: monoLoader.status === FontLoader.Ready ? monoLoader.name : "Space Mono"

    // ---- Low-wakeup clock: 1 wakeup/min at idle unless showSeconds=true ----
    property date now: new Date()

    function msUntilNextMinute(): int {
        const d = new Date();
        return Math.max(250, (60 - d.getSeconds()) * 1000 - d.getMilliseconds() + 20);
    }

    Timer {
        id: clockTimer
        running: root.visible
        repeat: root.showSeconds
        interval: root.showSeconds ? 1000 : root.msUntilNextMinute()
        onTriggered: {
            root.now = new Date();
            if (!root.showSeconds) {
                clockTimer.interval = root.msUntilNextMinute();
                clockTimer.restart();
            }
        }
    }

    readonly property string hhText: root.clock24
        ? Qt.formatTime(root.now, "hh")
        : String(root.now.getHours() % 12 || 12)
    readonly property string mmText: Qt.formatTime(root.now, "mm")
    readonly property string dateText: Qt.locale().toString(root.now, "ddd · d MMM")

    // ---- Staged power-on self-test (runs once at start, 0 Hz afterward) ----
    property real knurl: root.animateStartup ? 0 : 1
    property real testSweep: 0
    property real face: root.animateStartup ? 0 : 1
    property int step: root.animateStartup ? 0 : 4

    SequentialAnimation {
        running: root.animateStartup
        PauseAnimation { duration: 250 }
        NumberAnimation { target: root; property: "knurl"; to: 1; duration: 650; easing.type: Easing.InOutSine }
        PropertyAction { target: root; property: "step"; value: 1 }
        NumberAnimation { target: root; property: "testSweep"; to: 1; duration: 600; easing.type: Easing.OutCubic }
        PropertyAction { target: root; property: "step"; value: 2 }
        PauseAnimation { duration: 120 }
        NumberAnimation { target: root; property: "testSweep"; to: 0; duration: 550; easing.type: Easing.InOutCubic }
        PropertyAction { target: root; property: "step"; value: 3 }
        NumberAnimation { target: root; property: "face"; to: 1; duration: 450; easing.type: Easing.OutQuart }
        PropertyAction { target: root; property: "step"; value: 4 }
    }

    // ---- 32-glyph tachometer & spring needle ----
    readonly property int glyphCount: 32
    property bool busy: false
    property bool ok: false
    property bool flash: false
    property bool fail: false
    property real wave: 0

    NumberAnimation on wave {
        running: root.visible && root.busy
        from: 0
        to: 1
        duration: 600
        loops: Animation.Infinite
    }

    readonly property real level: root.ok ? 1 : root.busy ? 0.94 : Math.max(root.testSweep, Math.min(pwd.text.length / root.glyphCount, 1))
    property real needle: root.level
    Behavior on needle {
        enabled: root.step >= 3
        SpringAnimation { spring: 4; damping: 0.26; epsilon: 0.002 }
    }

    function dialDeg(v: real): real {
        return -84 + 168 * v;
    }

    SequentialAnimation {
        id: deniedAnim
        loops: 3
        PropertyAction { target: root; property: "flash"; value: true }
        PauseAnimation { duration: 110 }
        PropertyAction { target: root; property: "flash"; value: false }
        PauseAnimation { duration: 90 }
    }

    // ---- Session wheel ----
    // qmllint disable unqualified
    readonly property var sddmRef: typeof sddm !== "undefined" ? sddm : null
    readonly property var sessionModelRef: typeof sessionModel !== "undefined" ? sessionModel : null
    readonly property var userModelRef: typeof userModel !== "undefined" ? userModel : null
    readonly property var keyboardRef: typeof keyboard !== "undefined" ? keyboard : null
    // qmllint enable unqualified

    property int sessionIdx: root.sessionModelRef ? Math.max(0, Number(root.sessionModelRef.lastIndex ?? 0)) : 0
    readonly property real sessionGapDeg: 22
    property real wheelRot: -root.sessionIdx * root.sessionGapDeg
    Behavior on wheelRot {
        SpringAnimation { spring: 5; damping: 0.35 }
    }

    function turnSession(delta: int): void {
        if (sessionLabels.count <= 0)
            return;
        root.sessionIdx = (root.sessionIdx + delta + sessionLabels.count) % sessionLabels.count;
    }

    // ---- Outer power ring ----
    readonly property var powerActions: [
        { label: root.tr("sleep"), angle: 37, can: Boolean(root.sddmRef?.canSuspend), run: () => { if (root.sddmRef) root.sddmRef.suspend(); } },
        { label: root.tr("reboot"), angle: 52, can: Boolean(root.sddmRef?.canReboot), run: () => { if (root.sddmRef) root.sddmRef.reboot(); } },
        { label: root.tr("power off"), angle: 68, can: Boolean(root.sddmRef?.canPowerOff), run: () => { if (root.sddmRef) root.sddmRef.powerOff(); } }
    ]
    property int powerIdx: -1

    function nextPowerIdx(fromIdx: int, delta: int): int {
        for (let j = fromIdx + delta; j >= 0 && j < root.powerActions.length; j += delta) {
            if (root.powerActions[j].can)
                return j;
        }
        return fromIdx;
    }

    function hasAnyPower(): bool {
        return root.nextPowerIdx(-1, 1) >= 0;
    }

    function cycleKeyboardLayout(): void {
        if (!root.keyboardRef || !root.keyboardRef.layouts)
            return;
        const n = root.keyboardRef.layouts.length;
        if (n > 1)
            root.keyboardRef.currentLayout = (Number(root.keyboardRef.currentLayout) + 1) % n;
    }

    readonly property string kbShortName: {
        if (!root.keyboardRef || !root.keyboardRef.layouts)
            return "";
        const idx = Number(root.keyboardRef.currentLayout ?? 0);
        const item = root.keyboardRef.layouts[idx];
        return item && item.shortName ? String(item.shortName) : "";
    }

    function handleNavKey(event: KeyEvent): bool {
        if (root.powerIdx >= 0) {
            if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
                root.powerIdx = root.nextPowerIdx(root.powerIdx, event.key === Qt.Key_Right ? 1 : -1);
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                const act = root.powerActions[root.powerIdx];
                root.powerIdx = -1;
                if (act && act.can)
                    act.run();
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Escape) {
                root.powerIdx = -1;
            } else if (event.key !== Qt.Key_Up) {
                root.powerIdx = -1;
                return false;
            }
            return true;
        }
        if (event.key === Qt.Key_Up) {
            const nxt = root.nextPowerIdx(-1, 1);
            if (nxt >= 0) {
                root.powerIdx = nxt;
                return true;
            }
            return false;
        }
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
            root.turnSession(event.key === Qt.Key_Right ? 1 : -1);
            return true;
        }
        return false;
    }

    // ---- User selection & login submission ----
    property int userIdx: root.userModelRef ? Math.max(0, Number(root.userModelRef.lastIndex ?? 0)) : 0

    function pickUser(delta: int): void {
        if (userNames.count <= 0)
            return;
        root.userIdx = (root.userIdx + delta + userNames.count) % userNames.count;
        const item = userNames.itemAt(root.userIdx);
        if (item)
            userInput.text = item.userName;
        pwd.text = "";
        root.fail = false;
        root.pamMessage = "";
    }

    Component.onCompleted: {
        if (userInput.text === "" && userNames.count > 0) {
            const clamped = Math.min(root.userIdx, userNames.count - 1);
            const item = userNames.itemAt(clamped);
            if (item)
                userInput.text = item.userName;
        }
        (userInput.text !== "" ? pwd : userInput).forceActiveFocus();
    }

    property bool loginQueued: false
    property string pamMessage: ""

    function submitLogin(): void {
        if (root.busy || root.ok)
            return;
        const who = userInput.text.trim();
        if (who === "") {
            userInput.forceActiveFocus();
            return;
        }
        if (root.step < 4) {
            root.loginQueued = true;
            return;
        }
        root.loginQueued = false;
        root.busy = true;
        root.fail = false;
        root.pamMessage = "";
        if (root.sddmRef)
            root.sddmRef.login(who, pwd.text, root.sessionIdx);
    }

    onStepChanged: {
        if (root.step === 4 && root.loginQueued)
            root.submitLogin();
    }

    Connections {
        target: root.sddmRef
        enabled: root.sddmRef !== null

        function onLoginFailed(): void {
            root.busy = false;
            root.fail = true;
            pwd.text = "";
            deniedAnim.restart();
            pwd.forceActiveFocus();
        }

        function onLoginSucceeded(): void {
            root.busy = false;
            root.ok = true;
        }

        function onInformationMessage(message: string): void {
            root.pamMessage = message;
        }
    }

    // ---- Shared inline components ----
    component MonoLabel: Text {
        property real px: 12
        textFormat: Text.PlainText
        font {
            family: root.fontMono
            pixelSize: Math.max(9, Math.round(px))
            letterSpacing: Math.max(9, Math.round(px)) * 0.14
            capitalization: Font.AllUppercase
        }
        color: root.grey
    }

    component ArcText: Item {
        id: arc

        property string text: ""
        property real r: 100
        property real a: 0
        property real px: 12
        property color color: root.grey
        property bool button: false
        property int hoverCount: 0
        signal hit()

        readonly property string up: text.toUpperCase()
        readonly property real safeR: Math.max(40, r)
        readonly property int safePx: Math.max(9, Math.round(px))

        FontMetrics {
            id: fm
            font {
                family: root.fontMono
                pixelSize: arc.safePx
            }
        }

        readonly property real adv: fm.advanceWidth("M") + arc.safePx * 0.14

        Repeater {
            model: arc.up.split("")

            Text {
                required property string modelData
                required property int index

                readonly property real charAngle: arc.a + (index + 0.5 - arc.up.length / 2) * arc.adv / arc.safeR * 180 / Math.PI
                x: arc.safeR * Math.sin(charAngle * Math.PI / 180) - width / 2
                y: -arc.safeR * Math.cos(charAngle * Math.PI / 180) - height / 2
                rotation: charAngle
                textFormat: Text.PlainText
                text: modelData
                font {
                    family: root.fontMono
                    pixelSize: arc.safePx
                }
                color: arc.button && arc.hoverCount > 0 ? root.fg : arc.color

                MouseArea {
                    x: (parent.width - arc.adv) / 2
                    y: -8
                    width: arc.adv
                    height: parent.height + 16
                    enabled: arc.button
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onContainsMouseChanged: arc.hoverCount += containsMouse ? 1 : -1
                    onClicked: arc.hit()
                }
            }
        }
    }

    component PolarTick: Rectangle {
        property real a: 0
        property real r: 0
        x: r * Math.sin(a * Math.PI / 180) - width / 2
        y: -r * Math.cos(a * Math.PI / 180) - height / 2
        rotation: a
    }

    // ---- Main stage ----
    Item {
        id: stage

        anchors.fill: parent
        opacity: root.ok ? 0 : 1
        Behavior on opacity {
            SequentialAnimation {
                PauseAnimation { duration: 250 }
                NumberAnimation { duration: 400 }
            }
        }

        MouseArea {
            anchors.fill: parent
            property real wheelAcc: 0
            property int wheelDir: 0
            onClicked: pwd.forceActiveFocus()
            onWheel: wheel => {
                const dy = wheel.angleDelta.y;
                if (dy === 0)
                    return;
                const dir = dy > 0 ? 1 : -1;
                if (wheelDir !== 0 && wheelDir !== dir)
                    wheelAcc = 0;
                wheelDir = dir;
                wheelAcc += dy;
                while (Math.abs(wheelAcc) >= 120) {
                    root.turnSession(wheelAcc < 0 ? 1 : -1);
                    wheelAcc += wheelAcc > 0 ? -120 : 120;
                }
            }
        }

        // Optional subtle dot grid
        Image {
            visible: root.showGrid
            anchors.fill: parent
            opacity: root.face
            fillMode: Image.Tile
            source: "data:image/svg+xml," + encodeURIComponent(
                `<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><circle cx="16" cy="16" r="1.5" fill="${root.s2}"/></svg>`
            )
        }

        // Top corners: brand mark left, Caps/Num indicators right
        Column {
            id: brandCorner
            anchors {
                top: parent.top
                left: parent.left
                topMargin: root.topPad
                leftMargin: root.sidePad
            }
            spacing: 4
            opacity: root.face

            Text {
                textFormat: Text.PlainText
                text: "MUDA"
                font {
                    family: root.fontDot
                    pixelSize: Math.max(20, Math.round(30 * Math.min(1.0, root.k + 0.15)))
                    weight: Font.Black
                }
                color: root.fg
            }
            MonoLabel {
                px: Math.max(9, Math.round(11 * Math.min(1.0, root.k + 0.2)))
                text: root.tr("login")
            }
        }

        Row {
            anchors {
                top: parent.top
                right: parent.right
                topMargin: root.topPad + 4
                rightMargin: root.sidePad
            }
            spacing: Math.max(14, Math.round(24 * Math.min(1.0, root.k + 0.2)))
            opacity: root.face

            Repeater {
                model: [
                    { label: root.tr("caps"), on: Boolean(root.keyboardRef?.capsLock) },
                    { label: root.tr("num"), on: Boolean(root.keyboardRef?.numLock) }
                ]

                Row {
                    required property var modelData
                    spacing: 8

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8
                        height: 8
                        radius: 4
                        color: parent.modelData.on ? root.fg : root.s3
                    }

                    MonoLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        px: Math.max(9, Math.round(11 * Math.min(1.0, root.k + 0.2)))
                        text: parent.modelData.label
                        color: parent.modelData.on ? root.fg : root.grey
                    }
                }
            }
        }

        // Portrait hero clock & date in the upper space (prevents empty black upper half on vertical screens)
        Column {
            visible: root.portrait
            opacity: root.face
            anchors {
                top: brandCorner.bottom
                topMargin: Math.max(28, Math.round(root.effH * 0.08))
                horizontalCenter: parent.horizontalCenter
            }
            spacing: 10

            MonoLabel {
                anchors.horizontalCenter: parent.horizontalCenter
                px: Math.max(11, Math.round(13 * Math.min(1.0, root.effW / 900)))
                text: root.dateText
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 4

                readonly property int heroPx: Math.max(64, Math.min(168, Math.round(root.effW * 0.16)))

                Text {
                    textFormat: Text.PlainText
                    text: root.hhText
                    font { family: root.fontDot; pixelSize: parent.heroPx; weight: Font.Black }
                    color: root.fg
                }
                Text {
                    textFormat: Text.PlainText
                    text: ":"
                    font { family: root.fontDot; pixelSize: parent.heroPx; weight: Font.Black }
                    color: root.fail ? root.red : root.mute
                }
                Text {
                    textFormat: Text.PlainText
                    text: root.mmText
                    font { family: root.fontDot; pixelSize: parent.heroPx; weight: Font.Black }
                    color: root.fg
                }
            }
        }

        // ---- Semicircular camera-dial & 32-glyph tachometer anchored at bottom center ----
        Item {
            id: dial

            x: stage.width / 2
            y: stage.height

            // Rotating outer knurl & session labels
            Item {
                rotation: root.wheelRot

                Repeater {
                    model: 180
                    PolarTick {
                        required property int index
                        readonly property real degAngle: index * 2.0
                        readonly property real front: root.knurl - ((degAngle + root.wheelRot) % 360 + 450) % 360 / 180
                        a: degAngle
                        r: root.dialR
                        width: Math.max(1.5, 2.5 * root.k)
                        height: Math.max(10, 22 * root.k)
                        visible: front >= 0 || root.knurl >= 1
                        color: front < 0.06 && root.knurl < 1 ? root.fg : root.mute
                    }
                }

                Repeater {
                    id: sessionLabels
                    model: root.sessionModelRef

                    ArcText {
                        required property int index
                        required property string name
                        readonly property real off: Math.abs(((a + root.wheelRot) % 360 + 540) % 360 - 180)
                        a: index * root.sessionGapDeg
                        r: root.dialR * 0.935
                        px: 14 * root.k
                        text: name
                        color: index === root.sessionIdx ? root.fg : root.grey
                        opacity: root.face * Math.max(0, 1 - off / 80) * (root.powerIdx < 0 ? 1 : 0.35)
                        button: opacity > 0.2
                        onHit: root.sessionIdx = index
                    }
                }
            }

            // Top index notch + hint arc
            Rectangle {
                width: Math.max(3, 5 * root.k)
                height: Math.max(12, 24 * root.k)
                radius: width / 2
                x: -width / 2
                y: -(root.dialR * 1.063)
                color: root.fg
                opacity: root.knurl
            }

            ArcText {
                r: root.dialR * 1.135
                px: 11 * root.k
                color: root.mute
                opacity: root.face
                text: root.hasAnyPower()
                    ? root.tr("←→ · session    ↑ · power    tab · user    enter · start")
                    : root.tr("←→ · session    tab · user    enter · start")
            }

            // Outer left: startup log steps + hostName; outer right: keyboard layout + power actions
            Repeater {
                model: [root.tr("dial"), root.tr("glyph"), root.tr("needle"), root.tr("auth")]

                ArcText {
                    required property string modelData
                    required property int index
                    readonly property bool done: root.step > index
                    readonly property string stateLabel: done ? (index === 3 ? root.tr("ready") : root.tr("ok")) : "··"
                    r: root.dialR * 1.112
                    a: -76 + index * 13
                    px: 11 * root.k
                    visible: root.step >= index
                    opacity: done ? 1 : 0.55
                    text: `0${index + 1} ${modelData} · ${stateLabel}`
                }
            }

            ArcText {
                r: root.dialR * 1.112
                a: -22
                px: 11 * root.k
                color: root.mute
                opacity: root.face
                text: root.sddmRef && root.sddmRef.hostName ? String(root.sddmRef.hostName) : ""
            }

            ArcText {
                r: root.dialR * 1.112
                a: 22
                px: 11 * root.k
                color: root.mute
                opacity: root.face
                button: Boolean(root.keyboardRef && root.keyboardRef.layouts && root.keyboardRef.layouts.length > 1)
                text: root.kbShortName
                onHit: root.cycleKeyboardLayout()
            }

            Repeater {
                model: root.powerActions

                ArcText {
                    required property var modelData
                    required property int index
                    r: root.dialR * 1.112
                    a: modelData.angle
                    px: 11 * root.k
                    button: modelData.can
                    color: !button ? root.mute : root.powerIdx === index ? root.fg : root.grey
                    opacity: root.face
                    text: modelData.label
                    onHit: modelData.run()
                }
            }

            PolarTick {
                a: root.powerActions[Math.max(0, root.powerIdx)].angle
                r: root.dialR * 1.165
                width: Math.max(3, 4 * root.k)
                height: Math.max(10, 16 * root.k)
                radius: width / 2
                color: root.fg
                opacity: root.powerIdx >= 0 ? 1 : 0
                Behavior on a { SpringAnimation { spring: 5; damping: 0.35 } }
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }

            // 32-glyph tachometer arc
            Repeater {
                model: root.glyphCount

                PolarTick {
                    required property int index
                    readonly property bool lit: index < Math.round(root.needle * root.glyphCount)
                    readonly property bool dip: root.busy && Math.abs(index - root.wave * root.glyphCount) < 2
                    a: root.dialDeg((index + 0.5) / root.glyphCount)
                    r: root.dialR * 0.802
                    width: Math.max(5, 10 * root.k)
                    height: Math.max(16, 36 * root.k)
                    radius: width / 2
                    visible: root.step >= 1 || root.testSweep > 0
                    color: root.flash ? root.red : lit && !dip ? root.fg : root.s3
                    Behavior on color { ColorAnimation { duration: 90 } }
                }
            }

            Repeater {
                model: 5

                MonoLabel {
                    required property int index
                    readonly property real rad: root.dialDeg(index / 4) * Math.PI / 180
                    readonly property real labelR: root.dialR * 0.866
                    x: labelR * Math.sin(rad) - width / 2
                    y: -labelR * Math.cos(rad) - height / 2
                    px: 13 * root.k
                    text: String(index * root.glyphCount / 4)
                    opacity: root.face
                }
            }

            // Inner 60-dot arc (shows live seconds when showSeconds=true, calm minute progress otherwise)
            Repeater {
                model: 60

                PolarTick {
                    required property int index
                    readonly property int activeTick: root.showSeconds ? root.now.getSeconds() : root.now.getMinutes()
                    a: root.dialDeg(index / 59)
                    r: root.dialR * 0.421
                    width: Math.max(3, 5 * root.k)
                    height: width
                    radius: width / 2
                    opacity: root.knurl
                    color: index === activeTick ? root.fg : index < activeTick ? root.mute : root.s2
                }
            }

            // Red-tipped tachometer needle
            Item {
                rotation: root.dialDeg(root.needle + (root.busy ? 0.015 * Math.sin(root.wave * 4 * Math.PI) : 0))
                opacity: root.step >= 1 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }

                Rectangle {
                    width: Math.max(2.5, 4 * root.k)
                    height: root.dialR * 0.303
                    radius: width / 2
                    x: -width / 2
                    y: -(root.dialR * 0.760)
                    color: root.fg

                    Rectangle {
                        width: parent.width
                        height: parent.height * 0.19
                        radius: parent.radius
                        color: root.red
                    }
                }
            }

            // Ignition red dot (fades out once face appears)
            Rectangle {
                width: Math.max(10, 16 * root.k)
                height: width
                radius: width / 2
                x: -width / 2
                y: -(root.dialR * 0.263)
                color: root.red
                opacity: 1 - root.face
            }

            // Landscape center clock + date stacked cleanly above userInput (in portrait, hero clock sits in upper half)
            Column {
                visible: !root.portrait
                anchors {
                    horizontalCenter: userInput.horizontalCenter
                    bottom: userInput.top
                    bottomMargin: Math.max(10, Math.round(18 * root.k))
                }
                opacity: root.face
                spacing: Math.max(2, Math.round(6 * root.k))

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 2

                    readonly property int dialClockPx: Math.max(44, Math.round(104 * root.k))

                    Text {
                        textFormat: Text.PlainText
                        text: root.hhText
                        font { family: root.fontDot; pixelSize: parent.dialClockPx; weight: Font.Black }
                        color: root.fg
                    }
                    Text {
                        textFormat: Text.PlainText
                        text: ":"
                        font { family: root.fontDot; pixelSize: parent.dialClockPx; weight: Font.Black }
                        color: root.fail ? root.red : root.mute
                    }
                    Text {
                        textFormat: Text.PlainText
                        text: root.mmText
                        font { family: root.fontDot; pixelSize: parent.dialClockPx; weight: Font.Black }
                        color: root.fg
                    }
                }

                MonoLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    px: 12 * root.k
                    text: root.dateText
                }
            }

            // User picker model + editable username field
            Repeater {
                id: userNames
                model: root.userModelRef

                Item {
                    required property string name
                    readonly property string userName: name
                }
            }

            TextInput {
                id: userInput

                width: Math.min(root.effW - 48, Math.max(200, Math.round(360 * root.k)))
                height: Math.max(26, Math.round(34 * root.k))
                x: -width / 2
                y: -(root.dialR * (root.portrait ? 0.24 : 0.128))
                opacity: root.face
                text: root.userModelRef && root.userModelRef.lastUser ? String(root.userModelRef.lastUser) : ""
                horizontalAlignment: TextInput.AlignHCenter
                font {
                    family: root.fontUi
                    pixelSize: Math.max(15, Math.round(24 * root.k))
                }
                color: root.fg
                selectionColor: root.s3
                selectedTextColor: root.fg

                MonoLabel {
                    anchors.centerIn: parent
                    visible: userInput.text === ""
                    px: 12 * root.k
                    text: root.tr("user")
                }

                onActiveFocusChanged: {
                    if (activeFocus)
                        selectAll();
                }

                onTextEdited: {
                    pwd.text = "";
                    root.fail = false;
                    root.pamMessage = "";
                }

                onAccepted: pwd.forceActiveFocus()

                Keys.onPressed: event => {
                    if (root.powerIdx < 0 && (event.key === Qt.Key_Left || event.key === Qt.Key_Right))
                        return;
                    if (root.handleNavKey(event)) {
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                        pwd.forceActiveFocus();
                        event.accepted = true;
                    }
                }
            }

            MonoLabel {
                x: -width / 2
                y: -(root.dialR * (root.portrait ? 0.12 : 0.068))
                px: 12 * root.k
                opacity: root.face
                color: root.flash || root.fail ? root.red : root.grey
                text: root.ok ? root.tr("welcome")
                    : root.busy ? root.tr("checking…")
                    : root.fail ? (root.pamMessage !== "" ? root.pamMessage : root.tr("denied · try again"))
                    : root.powerIdx >= 0 ? root.tr("enter · %1    ↓ · back").arg(root.powerActions[root.powerIdx].label)
                    : userInput.activeFocus ? root.tr("type user · tab")
                    : pwd.text.length > 0 ? root.tr("%1 · enter to start").arg(pwd.text.length)
                    : root.tr("type password")
            }
        }

        // Hidden real TextInput preserves keyboard layouts, dead keys, and IME while the tachometer draws feedback.
        TextInput {
            id: pwd

            width: 1
            height: 1
            opacity: 0
            focus: true
            enabled: !root.busy && !root.ok
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText

            onTextEdited: root.fail = false
            onAccepted: root.submitLogin()

            Keys.onPressed: event => {
                if (root.handleNavKey(event)) {
                    event.accepted = true;
                } else if (event.key === Qt.Key_Escape) {
                    pwd.text = "";
                    event.accepted = true;
                } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                    if (event.key === Qt.Key_Tab && userNames.count > 1)
                        root.pickUser(1);
                    else
                        userInput.forceActiveFocus();
                    event.accepted = true;
                }
            }
        }
    }
}
