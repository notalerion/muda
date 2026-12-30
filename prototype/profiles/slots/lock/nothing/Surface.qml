// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph lock content part: visual design adapted from glyph-rice lock/LockSurface.qml (GPL-3.0).
// Engine-hosted Item only (never a window, never registers PAM or WlSessionLock, zero steady-state timers).
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import Quickshell
import "../../../styles/nothing"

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

    readonly property real effW: Math.max(320, root.width > 0 ? root.width : 1280)
    readonly property real effH: Math.max(360, root.height > 0 ? root.height : 800)
    readonly property bool portrait: root.effW < root.effH
    readonly property real uiScale: Math.max(
        0.55,
        Math.min(1.0, Math.min(root.effW / (root.portrait ? 900 : 1600), root.effH / (root.portrait ? 1500 : 960)))
    )

    // Clamp clock pixel size to both width and height so HH:mm never overflows portrait monitors.
    readonly property int clockPx: Math.max(
        52,
        Math.min(240, Math.floor(Math.min(root.effW * 0.21, root.effH * (root.portrait ? 0.14 : 0.25))))
    )

    readonly property string hhText: {
        const h = Number(root.services?.clock?.hours ?? 0);
        return h < 10 ? ("0" + h) : String(h);
    }

    readonly property string mmText: {
        const m = Number(root.services?.clock?.minutes ?? 0);
        return m < 10 ? ("0" + m) : String(m);
    }

    readonly property string formattedDate: {
        const d = root.services?.clock?.date;
        if (d) {
            const locName = String(root.services?.i18n?.locale ?? "").trim();
            const loc = locName !== "" ? Qt.locale(locName) : Qt.locale();
            return loc.toString(d, loc.name === "en_US" ? "dddd · MMMM d" : "dddd · d MMMM");
        }
        return String(root.services?.clock?.dateText ?? "");
    }

    readonly property string contextLine: {
        const parts = [];
        const temp = String(root.services?.weather?.temp ?? "").trim();
        const desc = String(root.services?.weather?.description ?? "").trim();
        const city = String(root.services?.weather?.city ?? "").trim();
        if (temp !== "") {
            const wLabel = desc !== "" ? `${temp} ${desc}` : (city !== "" ? `${temp} ${city}` : temp);
            parts.push(wLabel);
        }
        const title = String(root.services?.media?.title ?? "").trim();
        const artist = String(root.services?.media?.artist ?? "").trim();
        if (title !== "")
            parts.push(artist !== "" ? `${title} — ${artist}` : title);
        return parts.join(" · ");
    }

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
            shakeAnim.restart();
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
            shakeAnim.restart();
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

    Component.onCompleted: root.ensureInputFocus(true)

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

    GlyphPalette {
        id: pal

        tokens: root.tokens
        services: root.services
    }

    GlyphFonts {
        id: glyphFonts
    }

    // Wave phase runs strictly while PAM is actively checking a password; 0 Hz at idle.
    property real busyWave: 0

    NumberAnimation on busyWave {
        running: root.visible && root.busy
        from: 0
        to: 1
        duration: 700
        loops: Animation.Infinite
    }

    // Solid monochrome lock canvas
    Rectangle {
        anchors.fill: parent
        color: pal.bg
    }

    MouseArea {
        anchors.fill: parent
        onPressed: mouse => {
            root.touched = true;
            root.ensureInputFocus(true);
            mouse.accepted = false;
        }
    }

    // Top bar: brand mark + notification count on the left, online/offline + battery segments on the right.
    Item {
        id: topBar

        opacity: root.asks ? 1 : 0

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: Math.max(18, Math.round(28 * root.uiScale))
            leftMargin: Math.max(20, Math.round(36 * root.uiScale))
            rightMargin: Math.max(20, Math.round(36 * root.uiScale))
        }
        height: 24

        Row {
            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
            }
            spacing: 12

            DotMark {
                anchors.verticalCenter: parent.verticalCenter
                dotColor: pal.fg
                centerColor: pal.accent
            }

            GlyphLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: root.notifCount > 0
                    ? (root.notifCount === 1
                        ? `1 ${root.tr("notification")}`
                        : `${root.notifCount} ${root.tr("notifications")}`)
                    : root.tr("locked")
                px: Math.max(10, Math.round(11 * root.uiScale))
                color: root.notifCount > 0 ? pal.fg : pal.grey
            }
        }

        Row {
            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            spacing: 14

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6
                    height: 6
                    radius: 3
                    color: root.netConnected ? pal.fg : pal.mute
                }

                GlyphLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.netLabel
                    px: Math.max(10, Math.round(11 * root.uiScale))
                    color: pal.grey
                }
            }

            Row {
                visible: root.hasBattery
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    visible: root.backup
                    anchors.verticalCenter: parent.verticalCenter
                    width: 7
                    height: 7
                    radius: 3.5
                    color: pal.danger
                }

                GlyphSegments {
                    visible: !root.backup
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 10
                    count: 5
                    gap: 2
                    value: root.batteryPct / 100
                    onColor: (!root.batteryCharging && root.batteryPct <= 20) ? pal.danger : pal.fg
                    offColor: pal.s3
                }

                GlyphLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.backup ? root.reserve.leftText : root.batteryCharging ? `${root.batteryPct}%+` : `${root.batteryPct}%`
                    px: Math.max(10, Math.round(11 * root.uiScale))
                    color: root.backup ? pal.fg : (!root.batteryCharging && root.batteryPct <= 20) ? pal.danger : pal.grey
                }
            }
        }
    }

    // Upper-center hero clock, date, and optional weather/media summary
    Column {
        id: clockBlock

        opacity: root.asks ? 1 : 0

        anchors {
            top: topBar.bottom
            topMargin: Math.max(16, Math.round(root.effH * (root.portrait ? 0.08 : 0.06)))
            left: parent.left
            right: parent.right
            leftMargin: 24
            rightMargin: 24
        }
        spacing: Math.max(8, Math.round(14 * root.uiScale))

        GlyphLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.formattedDate
            px: Math.max(11, Math.round(13 * root.uiScale))
            color: pal.grey
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Math.max(2, Math.round(root.clockPx * 0.03))

            GlyphNum {
                text: root.hhText
                px: root.clockPx
                color: pal.fg
            }

            GlyphNum {
                text: ":"
                px: root.clockPx
                color: root.hasError ? pal.danger : pal.mute
            }

            GlyphNum {
                text: root.mmText
                px: root.clockPx
                color: pal.fg
            }
        }

        GlyphLabel {
            visible: root.contextLine !== ""
            width: Math.min(parent.width, 680)
            anchors.horizontalCenter: parent.horizontalCenter
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            maximumLineCount: 1
            text: root.contextLine
            px: Math.max(10, Math.round(12 * root.uiScale))
            color: pal.grey
        }
    }

    // Lower-center authentication cluster: 32-dot avatar ring, user name, dot password pill, status line.
    Column {
        id: authBlock

        // Not `visible`: the field keeps the focus, so the first key is not lost
        opacity: root.asks ? 1 : 0

        readonly property int ringDiameter: Math.max(64, Math.round(92 * root.uiScale))
        readonly property int pillHeight: Math.max(44, Math.round(56 * root.uiScale))
        readonly property int pillWidth: Math.max(180, Math.min(Math.round(360 * root.uiScale), Math.floor(root.effW - 48)))

        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: Math.max(24, Math.round(root.effH * 0.09))
        }
        spacing: Math.max(10, Math.round(14 * root.uiScale))

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: authBlock.ringDiameter
            height: authBlock.ringDiameter

            GlyphRing {
                anchors.fill: parent
                count: 32
                dotSize: Math.max(4, Math.round(authBlock.ringDiameter * 0.055))
                value: root.hasError
                    ? 1.0
                    : (root.shownLength > 0 ? Math.min(1.0, 0.25 + root.shownLength * 0.08) : 1.0)
                onColor: root.hasError ? pal.danger : pal.fg
                offColor: pal.s3
            }

            GlyphDotAvatar {
                anchors {
                    fill: parent
                    margins: Math.max(12, Math.round(authBlock.ringDiameter * 0.18))
                }
                fgColor: pal.fg
                dimColor: pal.s3
                accentColor: pal.accent
                initial: root.userName
                activeAccent: root.hasError
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: root.userName
            color: pal.fg
            font {
                family: glyphFonts.ui
                pixelSize: Math.max(14, Math.round(20 * root.uiScale))
                weight: Font.Medium
            }
        }

        // Password pill container with shake offset on error
        Item {
            width: authBlock.pillWidth
            height: authBlock.pillHeight
            anchors.horizontalCenter: parent.horizontalCenter

            Rectangle {
                id: pwdPill

                property real shakeOffset: 0

                x: Math.round(shakeOffset)
                width: parent.width
                height: parent.height
                radius: height / 2
                color: pal.s1
                border {
                    width: 1
                    color: root.hasError ? pal.danger : (pwdInput.activeFocus ? pal.fg : pal.s3)
                }

                // Real TextInput preserves IME/dead-keys/Compose/Ctrl+U while visual dots draw the Glyph look.
                TextInput {
                    id: pwdInput

                    anchors.fill: parent
                    opacity: 0
                    focus: true
                    enabled: !root.busy
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText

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
                    Keys.onReleased: pwdInput.keyAt = Date.now()
                    Keys.onEscapePressed: event => {
                        if (pwdInput.text.length > 0) {
                            pwdInput.text = "";
                            event.accepted = true;
                        }
                    }
                }

                Row {
                    id: dotsRow

                    readonly property int rowH: Math.max(16, Math.round(22 * root.uiScale))

                    anchors.centerIn: parent
                    height: rowH
                    spacing: Math.max(8, Math.round(12 * root.uiScale))

                    Repeater {
                        id: typedDots

                        model: Math.min(root.shownLength, 16)

                        Rectangle {
                            required property int index

                            readonly property real dist: Math.abs(root.busyWave * (typedDots.count + 2) - 1 - index)

                            y: Math.round((dotsRow.rowH - height) / 2)
                            width: Math.max(8, Math.round(10 * root.uiScale))
                            height: width
                            radius: width / 2
                            color: root.hasError ? pal.danger : pal.fg
                            opacity: (root.busy && dist > 1.2) ? 0.3 : 1.0
                        }
                    }

                    GlyphLabel {
                        visible: root.shownLength > 16
                        y: Math.round((dotsRow.rowH - height) / 2)
                        text: `+${root.shownLength - 16}`
                        px: Math.max(9, Math.round(10 * root.uiScale))
                        color: root.hasError ? pal.danger : pal.fg
                    }

                    // Nothing Red active caret (steady: zero periodic blink timers while idle)
                    Rectangle {
                        visible: !root.busy
                        y: 0
                        width: 2
                        height: dotsRow.rowH
                        radius: 1
                        color: pal.accent
                        opacity: pwdInput.activeFocus ? 1.0 : 0.45
                    }

                    Repeater {
                        model: Math.max(0, 6 - root.shownLength)

                        Rectangle {
                            y: Math.round((dotsRow.rowH - height) / 2)
                            width: Math.max(8, Math.round(10 * root.uiScale))
                            height: width
                            radius: width / 2
                            color: pal.s3
                        }
                    }
                }

                SequentialAnimation {
                    id: shakeAnim

                    loops: 2

                    NumberAnimation {
                        target: pwdPill
                        property: "shakeOffset"
                        to: -10
                        duration: 45
                    }

                    NumberAnimation {
                        target: pwdPill
                        property: "shakeOffset"
                        to: 10
                        duration: 75
                    }

                    NumberAnimation {
                        target: pwdPill
                        property: "shakeOffset"
                        to: 0
                        duration: 45
                    }
                }
            }
        }

        GlyphLabel {
            width: authBlock.pillWidth
            anchors.horizontalCenter: parent.horizontalCenter
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            maximumLineCount: 1
            text: root.busy
                ? root.tr("checking...")
                : (root.hasError ? root.rawError : root.tr("enter password"))
            px: Math.max(10, Math.round(11 * root.uiScale))
            color: root.hasError ? pal.danger : pal.grey
        }
    }
}
