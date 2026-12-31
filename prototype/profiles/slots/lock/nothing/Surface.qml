// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/sddm/glyph/Main.qml (the gauge)
// Engine-hosted Item only (never a window, never registers PAM or WlSessionLock, one tick a second for the dots while it is seen).
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import Quickshell
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

Item {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false

    property bool errorDismissed: false
    property bool awaitingResult: false
    property int submittedLength: 0
    property int focusTries: 0
    readonly property int maxFocusTries: 15

    readonly property bool busy: Boolean(root.services?.session?.busy)
    readonly property string rawError: String(root.services?.session?.error ?? "")
    readonly property bool hasError: !root.busy && !root.awaitingResult && root.rawError !== "" && !root.errorDismissed
    readonly property int shownLength: root.busy ? root.submittedLength : pwdInput.text.length

    // Recover keyboard focus after s2idle or keyboard hotplug without stealing focus from another monitor's active lock surface.
    readonly property var hostWindow: Window.window
    readonly property var qtApp: Qt.application
    readonly property bool winActive: Window.active
    // Clock and password on the main screen only; elsewhere nothing, until a key or a click there
    property bool touched: false
    readonly property bool asks: !root.screen || !root.services?.displays?.main || root.services.displays.main === root.screen.name || root.touched || root.shownLength > 0 || root.hasError
    readonly property bool canTakeFocus: root.visible
        && root.committed
        && !root.busy
        && root.hostWindow !== null
        && (root.winActive || root.qtApp?.state !== Qt.ApplicationActive)

    readonly property string formattedDate: {
        const d = root.services?.clock?.date;
        if (d) {
            const locName = String(root.services?.i18n?.locale ?? "").trim();
            const loc = locName !== "" ? Qt.locale(locName) : Qt.locale();
            return loc.toString(d, "ddd · d MMM");
        }
        return String(root.services?.clock?.dateText ?? "");
    }

    readonly property string contextLine: {
        const parts = [];
        const temp = String(root.services?.weather?.temp ?? "").trim();
        const desc = String(root.services?.weather?.description ?? "").trim();
        const city = String(root.services?.weather?.city ?? "").trim();
        if (temp !== "" && !temp.startsWith("--")) {
            const wLabel = desc !== "" ? `${temp} ${desc}` : (city !== "" ? `${temp} ${city}` : temp);
            parts.push(wLabel);
        }
        return parts.join(" · ");
    }

    readonly property string song: String(root.services?.media?.title ?? "").trim()

    readonly property string localCover: {
        const url = String(root.services?.media?.artUrl ?? "");
        return url.startsWith("file:///") ? url : "";
    }

    readonly property bool canSleep: root.services?.session?.canSuspend === true
    property bool sleepPicked: false

    property int step: 0
    property real knurl: 0
    property real test: 0
    property real face: 0
    property bool flash: false
    readonly property int marks: 32
    readonly property real level: root.busy ? 0.94 : Math.max(root.test, Math.min(root.shownLength / root.marks, 1))
    property real needle: root.level
    Behavior on needle { enabled: root.step >= 3 && Theme.moving; SpringAnimation { spring: 4; damping: 0.26; epsilon: 0.002 } }

    readonly property var facts: [
        `${root.tr("notifications")} · ${root.notifCount}`,
        `${root.tr("network")} · ${root.netLabel}`,
        ...(root.hasBattery ? [`${root.tr("battery")} · ${root.backup ? root.reserve.leftText : `${root.batteryPct}%${root.batteryCharging ? "+" : ""}`}`] : []),
        `${root.tr("lock")} · ${root.busy ? root.tr("checking") : root.tr("ready")}`
    ]

    readonly property int notifCount: Math.max(0, Number(root.services?.notifications?.count ?? 0))
    readonly property bool hasBattery: Boolean(root.services?.power?.hasBattery)
    readonly property int batteryPct: Math.max(0, Math.min(100, Number(root.services?.power?.batteryPercent ?? 100)))
    readonly property bool batteryCharging: Boolean(root.services?.power?.charging)
    readonly property var reserve: root.services?.power?.reserve ?? null
    readonly property bool backup: Boolean(root.reserve?.on)
    readonly property bool netConnected: Boolean(root.services?.network?.connected)
    // Never reveal network SSID on the lock screen.
    readonly property string netLabel: root.netConnected ? root.tr("online") : root.tr("offline")

    readonly property string userName: {
        const u = String(root.services?.system?.user ?? "").trim();
        return u !== "" ? u : "user";
    }

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function deg(v: real): real {
        return -84 + 168 * v;
    }

    function sleep(): void {
        root.sleepPicked = false;
        if (root.canSleep)
            root.services.session.suspend();
    }

    function wake(): void {
        if (Theme.moving) {
            ignition.restart();
            return;
        }
        root.knurl = 1;
        root.face = 1;
        root.step = 4;
    }

    function ensureInputFocus(resetTries: bool): void {
        if (resetTries)
            root.focusTries = 0;
        if (!pwdInput.activeFocus && root.canTakeFocus)
            pwdInput.forceActiveFocus();
        root.syncFocusRetryTimer();
    }

    function syncFocusRetryTimer(): void {
        const shouldRun = !pwdInput.activeFocus && root.canTakeFocus && root.focusTries < root.maxFocusTries;
        if (shouldRun && !focusRetryTimer.running)
            focusRetryTimer.start();
        else if (!shouldRun && focusRetryTimer.running)
            focusRetryTimer.stop();
    }

    function finishAuthAttempt(): void {
        root.awaitingResult = false;
        root.submittedLength = 0;
        if (root.rawError !== "") {
            root.errorDismissed = false;
            denied.restart();
        }
        root.ensureInputFocus(true);
    }

    function submitPassword(): void {
        if (root.busy || pwdInput.text.length === 0)
            return;
        const pw = pwdInput.text;
        root.submittedLength = pw.length;
        pwdInput.text = "";
        root.errorDismissed = true;
        root.awaitingResult = true;
        if (root.services?.session && typeof root.services.session.authenticate === "function")
            root.services.session.authenticate(pw);
        // Handle synchronous stub completion immediately; async PAM waits for onBusyChanged -> false.
        if (!root.busy)
            root.finishAuthAttempt();
    }

    anchors.fill: parent
    implicitWidth: 1280
    implicitHeight: 800

    onBusyChanged: {
        if (!root.busy) {
            if (root.awaitingResult)
                root.finishAuthAttempt();
            else
                root.submittedLength = 0;
        }
    }

    onRawErrorChanged: {
        if (!root.busy && !root.awaitingResult && root.rawError !== "") {
            root.errorDismissed = false;
            denied.restart();
        }
    }

    onCanTakeFocusChanged: {
        if (root.canTakeFocus)
            root.ensureInputFocus(true);
        else
            root.syncFocusRetryTimer();
    }

    onWinActiveChanged: {
        if (root.winActive)
            root.ensureInputFocus(true);
    }

    Component.onCompleted: {
        root.ensureInputFocus(true);
        root.wake();
    }

    Connections {
        target: Qt.application

        function onStateChanged(): void {
            if (root.canTakeFocus)
                root.ensureInputFocus(true);
        }
    }

    Timer {
        id: focusRetryTimer

        interval: 200
        repeat: true
        onTriggered: {
            root.focusTries += 1;
            root.ensureInputFocus(false);
        }
    }

    HoverHandler {
        onHoveredChanged: {
            if (hovered)
                root.ensureInputFocus(true);
        }
    }

    Skin {
        tokens: root.tokens
        services: root.services
    }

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

    property real wave: 0

    NumberAnimation on wave {
        running: root.visible && root.busy
        from: 0
        to: 1
        duration: 600
        loops: Animation.Infinite
    }

    SystemClock {
        id: clock

        enabled: root.visible && root.asks
        precision: SystemClock.Seconds
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.bg
    }

    MouseArea {
        anchors.fill: parent
        onPressed: mouse => {
            root.touched = true;
            root.ensureInputFocus(true);
            mouse.accepted = false;
        }
    }

    Item {
        id: stage

        readonly property real s: Math.max(0.1, Math.min(root.width / 1800, root.height / 1000, Math.max(root.width / 1920, root.height / 1080)))

        width: root.width / stage.s
        height: root.height / stage.s
        scale: stage.s
        transformOrigin: Item.TopLeft
        opacity: root.asks ? 1 : 0

        TextInput {
            id: pwdInput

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

            onActiveFocusChanged: {
                if (pwdInput.activeFocus) {
                    root.focusTries = 0;
                    root.syncFocusRetryTimer();
                } else if (root.canTakeFocus) {
                    root.focusTries = 0;
                    Qt.callLater(() => root.ensureInputFocus(false));
                } else {
                    root.syncFocusRetryTimer();
                }
            }

            onTextEdited: {
                if (root.rawError !== "")
                    root.errorDismissed = true;
            }

            onAccepted: root.submitPassword()

            // The space that wakes the screen is no part of the password; a second one is
            property real keyAt: 0

            Keys.onSpacePressed: event => event.accepted = pwdInput.text === "" && Date.now() - pwdInput.keyAt > 5000
            Keys.onPressed: event => {
                const key = event.key;
                if (!root.sleepPicked) {
                    root.sleepPicked = key === Qt.Key_Up && root.canSleep;
                    event.accepted = root.sleepPicked;
                    return;
                }
                if (key === Qt.Key_Return || key === Qt.Key_Enter)
                    root.sleep();
                else if (key !== Qt.Key_Up)
                    root.sleepPicked = false;
                event.accepted = [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Up, Qt.Key_Down, Qt.Key_Escape].includes(key);
            }
            Keys.onReleased: pwdInput.keyAt = Date.now()
            Keys.onEscapePressed: event => {
                root.sleepPicked = false;
                if (pwdInput.text.length > 0) {
                    pwdInput.text = "";
                    event.accepted = true;
                }
            }
        }

        Image {
            anchors.fill: parent
            opacity: root.face
            fillMode: Image.Tile
            source: "data:image/svg+xml," + encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><circle cx="16" cy="16" r="1.5" fill="${Theme.s2}"/></svg>`)
        }

        Item {
            x: stage.width / 2
            y: stage.height

            Repeater {
                model: 121

                Polar {
                    required property int index
                    readonly property real late: root.knurl - index / 120

                    a: -90 + index * 1.5
                    r: 760
                    width: 2.5
                    height: 22
                    visible: late >= 0
                    color: late < 0.06 && root.knurl < 1 ? Theme.fg : Theme.mute
                }
            }

            Arc {
                r: 712
                px: 14
                text: root.contextLine.length > 56 ? root.contextLine.slice(0, 55) + "…" : root.contextLine
                color: Theme.fg
                opacity: root.face
            }

            Rectangle {
                x: -2.5
                y: -808
                width: 5
                height: 24
                radius: 2.5
                color: Theme.fg
                opacity: root.knurl
            }

            Arc {
                r: 860
                px: 11
                opacity: root.face
                text: `esc · ${root.tr("clear")}      ${root.canSleep ? `↑ · ${root.tr("sleep")}      ` : ""}enter · ${root.tr("unlock")}`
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
                text: root.services?.layouts?.active?.mark ?? ""
            }

            Arc {
                r: 845
                a: 52
                visible: root.canSleep
                button: true
                opacity: root.face
                color: root.sleepPicked ? Theme.fg : Theme.grey
                text: root.tr("sleep")
                onHit: root.sleep()
            }

            Polar {
                a: 52
                r: 885
                width: 4
                height: 16
                radius: 2
                color: Theme.fg
                visible: root.sleepPicked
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
                    color: root.flash ? Theme.red : lit && !dip ? Theme.fg : Theme.s3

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
                    readonly property int second: clock.date.getSeconds()

                    a: root.deg(index / 59)
                    r: 320
                    width: 5
                    height: 5
                    radius: 2.5
                    opacity: root.knurl
                    color: index === second ? Theme.fg : index < second ? Theme.mute : Theme.s2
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
                    color: Theme.fg

                    Rectangle {
                        width: 4
                        height: 44
                        radius: 2
                        color: Theme.accent
                    }
                }
            }

            Rectangle {
                x: -8
                y: -200
                width: 16
                height: 16
                radius: 8
                color: Theme.accent
                opacity: 1 - root.face
            }

            Num {
                x: -width / 2
                y: -262
                opacity: root.face
                text: `${Theme.hh(clock.date)}:${Qt.formatTime(clock.date, "mm")}`
                font.pixelSize: 130
            }

            Small {
                x: -width / 2
                y: -128
                text: root.formattedDate
                opacity: root.face
            }

            Text {
                x: -width / 2
                y: -102
                width: Math.min(implicitWidth, 420)
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.userName
                font { family: Theme.ui; pixelSize: 24 }
                color: Theme.fg
                opacity: root.face
            }

            Small {
                x: -width / 2
                y: -56
                width: Math.min(implicitWidth, 560)
                elide: Text.ElideRight
                opacity: root.face
                color: root.hasError ? Theme.red : Theme.grey
                text: root.busy ? root.tr("checking...")
                    : root.sleepPicked ? `enter · ${root.tr("sleep")}      ↓ · ${root.tr("back")}`
                    : root.hasError ? root.rawError
                    : root.shownLength > 0 ? root.tr("enter to unlock") : root.tr("enter password")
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
                text: root.tr("locked")
            }
        }

        Rectangle {
            x: 44
            y: 112
            width: 400
            height: 124
            radius: Theme.corner(30)
            color: Theme.s1
            visible: root.song !== ""
            enabled: root.asks
            opacity: root.face

            Art {
                id: cover

                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 96
                height: 96
                step: 4
                url: root.localCover
            }

            Column {
                anchors { left: cover.right; leftMargin: 18; right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }

                Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    text: root.song
                    font { family: Theme.ui; pixelSize: 17; weight: Font.DemiBold }
                    color: Theme.fg
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    text: String(root.services?.media?.artist ?? "").trim()
                    font { family: Theme.ui; pixelSize: 13 }
                    color: Theme.grey
                }

                Item {
                    width: 1
                    height: 8
                }

                Controls {
                    size: 22
                    play: 42
                }
            }
        }

        Row {
            anchors { right: parent.right; rightMargin: 44 }
            y: 40
            spacing: 28
            opacity: root.face

            Repeater {
                model: [["caps", root.services?.system?.capsLock === true], ["num", root.services?.system?.numLock === true]]

                Row {
                    id: lamp

                    required property var modelData

                    spacing: 10

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8
                        height: 8
                        radius: 4
                        color: lamp.modelData[1] ? Theme.fg : Theme.s3
                    }

                    Small {
                        px: 11
                        text: lamp.modelData[0]
                        color: lamp.modelData[1] ? Theme.fg : Theme.grey
                    }
                }
            }
        }
    }

    component Small: Lb {
        font.pixelSize: Math.max(px, 10 / stage.s)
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
        property color color: Theme.grey
        property bool button: false
        property int over: 0
        readonly property real size: Math.max(arc.px, 10 / stage.s)
        readonly property real advance: metrics.advanceWidth + arc.size * 0.14
        readonly property real span: arc.text.length * arc.advance / arc.r * 180 / Math.PI

        signal hit

        TextMetrics {
            id: metrics

            text: "M"
            font { family: Theme.mono; pixelSize: arc.size }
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
                font { family: Theme.mono; pixelSize: arc.size }
                color: arc.button && arc.over > 0 ? Theme.fg : arc.color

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
