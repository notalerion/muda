// Adapted from end-4/dots-hyprland (modules/waffle/lock/WaffleLock.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Window
import Quickshell
import "../../../styles/windows"

// Lock content part only: the engine always owns WlSessionLock and PAM.
Item {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    // Fluent "decelerate max"
    readonly property list<real> decelerate: [0.1, 0.9, 0.2, 1, 1, 1]
    readonly property bool mustMap: false

    property bool passwordView: false
    // A refused password stays on screen until it is confirmed, as in Windows
    property bool errorShown: false
    property bool capsLock: false
    property bool magnified: false
    readonly property bool menuOpen: accessibilityButton.menuOpen || lockPowerButton.menuOpen
    property bool highContrast: false
    property int focusTries: 0
    readonly property int maxFocusTries: 15

    readonly property string wallpaperSource: {
        const scr = String(root.screen?.name ?? "");
        const svc = root.services?.wallpaper;
        if (svc && scr !== "" && typeof svc.forScreen === "function") {
            const perScreen = String(svc.forScreen(scr) ?? "");
            if (perScreen.length > 0)
                return svc.stillOf?.(perScreen) ?? perScreen;
        }
        const cur = String(svc?.current ?? "");
        if (cur.length > 0)
            return svc.stillOf?.(cur) ?? cur;
        return String(root.tokens?.background ?? "");
    }
    readonly property bool hasWallpaper: root.wallpaperSource.length > 0
    readonly property string avatarSource: {
        const sysAv = String(root.services?.system?.avatar ?? "");
        if (sysAv.length > 0)
            return sysAv;
        return String(root.tokens?.avatar ?? "");
    }
    readonly property string displayName: {
        const tok = String(root.tokens?.displayName ?? "").trim();
        if (tok.length > 0)
            return tok;
        const dn = String(root.services?.system?.displayName ?? "").trim();
        if (dn.length > 0)
            return dn;
        const u = String(root.services?.system?.user ?? "").trim();
        return u.length > 0 ? u : root.tr("Sign in");
    }
    readonly property bool clock24: root.tokens?.clock24 !== undefined
        ? Boolean(root.tokens.clock24)
        : (root.services?.clock?.clock24 !== undefined ? Boolean(root.services.clock.clock24) : true)
    readonly property string localeName: {
        const tok = String(root.tokens?.locale ?? "").trim();
        if (tok.length > 0)
            return tok;
        return String(root.services?.i18n?.locale ?? "").trim();
    }
    readonly property var activeLocale: root.localeName !== "" ? Qt.locale(root.localeName) : Qt.locale()
    readonly property bool authBusy: Boolean(root.services?.session?.busy)
    readonly property string authError: String(root.services?.session?.error ?? "")

    function tr(text: string): string {
        const svc = root.services?.i18n;
        if (svc && typeof svc.tr === "function") {
            const translated = String(svc.tr(text) ?? "");
            if (translated !== "")
                return translated;
        }
        return text;
    }

    readonly property var hostWindow: Window.window
    readonly property var qtApp: Qt.application
    readonly property bool winActive: Window.active
    // Clock on the main screen only; elsewhere the picture. A key or a click brings the password on any of them
    readonly property bool asks: !root.screen || !root.services?.displays?.main || root.services.displays.main === root.screen.name
    readonly property bool canTakeFocus: root.visible
        && root.committed
        && !root.authBusy
        && !root.menuOpen
        && root.hostWindow !== null
        && (root.winActive || root.qtApp?.state !== Qt.ApplicationActive)

    readonly property string formattedTime: {
        const dt = root.services?.clock?.date;
        if (dt) {
            return root.clock24
                ? Qt.formatTime(dt, "HH:mm")
                : `${dt.getHours() % 12 || 12}:${Qt.formatTime(dt, "mm")}`;
        }
        return String(root.services?.clock?.timeText ?? "");
    }

    readonly property string formattedDate: {
        const dt = root.services?.clock?.date;
        if (dt) {
            const fmt = root.activeLocale.name.toLowerCase().startsWith("es")
                ? "dddd, d 'de' MMMM"
                : root.activeLocale.name === "en_US" ? "dddd, MMMM d" : "dddd, d MMMM";
            return root.activeLocale.toString(dt, fmt);
        }
        return String(root.services?.clock?.dateText ?? "");
    }

    function focusTarget(): Item {
        if (!root.passwordView)
            return root;
        return root.errorShown ? errorOkButton : passwordInput;
    }

    function updateFocusRetry(): void {
        const target = root.focusTarget();
        const needRetry = target !== null && !target.activeFocus && root.canTakeFocus && root.focusTries < root.maxFocusTries;
        if (needRetry) {
            if (!focusRetryTimer.running)
                focusRetryTimer.start();
        } else if (focusRetryTimer.running) {
            focusRetryTimer.stop();
        }
    }

    function ensureFocus(resetTries: bool): void {
        if (resetTries)
            root.focusTries = 0;
        const target = root.focusTarget();
        if (target && !target.activeFocus && root.canTakeFocus)
            target.forceActiveFocus();
        root.updateFocusRetry();
    }

    function bumpIdleClear(): void {
        if (root.passwordView && !root.authBusy)
            idleClearTimer.restart();
        else
            idleClearTimer.stop();
    }

    function openPasswordView(initialText: string): void {
        if (!root.passwordView) {
            root.passwordView = true;
        }
        root.errorShown = false;
        passwordInput.forceActiveFocus();
        if (initialText.length > 0 && !root.authBusy)
            passwordInput.insert(passwordInput.cursorPosition, initialText);
        root.bumpIdleClear();
    }

    function returnToCurtain(): void {
        if (!root.passwordView || root.authBusy)
            return;
        idleClearTimer.stop();
        passwordInput.text = "";
        root.errorShown = false;
        accessibilityButton.closeMenu();
        lockPowerButton.closeMenu();
        root.passwordView = false;
        root.ensureFocus(true);
    }

    function dismissError(initialText: string): void {
        root.errorShown = false;
        passwordInput.forceActiveFocus();
        if (initialText.length > 0)
            passwordInput.insert(passwordInput.cursorPosition, initialText);
        root.bumpIdleClear();
    }

    function isPrintable(event): bool {
        return !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            && event.text.length > 0
            && !/[\x00-\x1f\x7f]/.test(event.text);
    }

    // No way to ask for the lock key itself: a letter tells it
    function watchCapsLock(event): void {
        if (event.key === Qt.Key_CapsLock)
            root.capsLock = !root.capsLock;
        else if (event.text.length === 1 && event.text.toLowerCase() !== event.text.toUpperCase())
            root.capsLock = (event.text === event.text.toUpperCase()) !== Boolean(event.modifiers & Qt.ShiftModifier);
    }

    function submitPassword(): void {
        if (root.authBusy || passwordInput.text.length === 0)
            return;
        idleClearTimer.stop();
        const pw = passwordInput.text;
        passwordInput.text = "";
        root.services.session.authenticate(pw);
    }

    Component.onCompleted: {
        Looks.sync(root.tokens, root.services, root.bus);
        root.passwordView = false;
        root.ensureFocus(true);
    }

    onTokensChanged: Looks.sync(root.tokens, root.services, root.bus)

    onAuthErrorChanged: root.errorShown = root.passwordView && root.authError.length > 0

    onAuthBusyChanged: {
        if (!root.authBusy)
            root.ensureFocus(true);
        root.bumpIdleClear();
    }

    onCanTakeFocusChanged: {
        if (root.canTakeFocus)
            root.ensureFocus(true);
        else
            root.updateFocusRetry();
    }

    onWinActiveChanged: {
        if (root.winActive)
            root.ensureFocus(true);
        else
            root.updateFocusRetry();
    }

    onActiveFocusChanged: {
        if (root.activeFocus && !root.passwordView)
            root.focusTries = 0;
        root.updateFocusRetry();
    }

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            Looks.sync(root.tokens, root.services, root.bus);
        }
    }

    Connections {
        target: Qt.application

        function onStateChanged(): void {
            if (root.canTakeFocus)
                root.ensureFocus(true);
        }
    }

    Timer {
        id: focusRetryTimer

        interval: 200
        repeat: true
        onTriggered: {
            root.focusTries += 1;
            root.ensureFocus(false);
        }
    }

    // Clear half-typed password and return to clock curtain after 30 s without a key (0 Hz at idle).
    Timer {
        id: idleClearTimer

        interval: 30000
        repeat: false
        onTriggered: {
            passwordInput.text = "";
            root.returnToCurtain();
        }
    }

    HoverHandler {
        onHoveredChanged: {
            if (hovered)
                root.ensureFocus(true);
        }
    }

    Keys.onPressed: event => {
        if (root.passwordView)
            return;
        if (event.key === Qt.Key_Shift
            || event.key === Qt.Key_Control
            || event.key === Qt.Key_Alt
            || event.key === Qt.Key_Meta
            || event.key === Qt.Key_Super_L
            || event.key === Qt.Key_Super_R
            || event.key === Qt.Key_CapsLock
            || event.key === Qt.Key_NumLock
            || event.key === Qt.Key_Escape) {
            return;
        }
        root.watchCapsLock(event);
        // The space that wakes the screen is no part of the password
        root.openPasswordView(root.isPrintable(event) && event.key !== Qt.Key_Space ? event.text : "");
        event.accepted = true;
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    // Same as login/windows/Main.qml, only when there is no picture to show
    Rectangle {
        visible: !root.hasWallpaper || bg.status === Image.Error
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#0b172a" }
            GradientStop { position: 0.55; color: "#13294b" }
            GradientStop { position: 1.0; color: "#0a1120" }
        }
    }

    StyledImage {
        id: bg

        z: 0
        width: root.width
        height: root.height
        visible: root.committed && root.hasWallpaper
        source: root.committed && root.hasWallpaper ? root.wallpaperSource : ""
        cache: false
        fillMode: Image.PreserveAspectCrop

    }

    MultiEffect {
        id: bgBlur

        z: 1
        anchors.fill: bg
        source: root.committed && bg.status === Image.Ready ? bg : null
        visible: source !== null && opacity > 0
        autoPaddingEnabled: false
        blurEnabled: source !== null
        blur: 1.0
        blurMax: 64
        scale: root.passwordView ? 1.08 : 1.0
        opacity: root.passwordView ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: 200
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: 350
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }
    }

    Rectangle {
        id: scrim

        z: 2
        anchors.fill: parent
        color: ColorUtils.transparentize("#000000", !root.passwordView ? 0.88 : root.highContrast ? 0 : 0.65)

        Behavior on color {
            ColorAnimation {
                duration: 200
            }
        }

        Item {
            id: focusedContent

            width: scrim.width
            height: scrim.height
            y: root.passwordView ? 0 : 48
            visible: root.passwordView
            opacity: root.passwordView ? 1 : 0

            Behavior on y {
                NumberAnimation {
                    duration: 333
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.decelerate
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: 180
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
                }
            }

            MouseArea {
                anchors.fill: parent
                onPressed: mouse => {
                    root.ensureFocus(true);
                    mouse.accepted = false;
                }
            }

            ColumnLayout {
                id: passwordGroup

                // From the top, so the picture stays put when the field gives way to a message
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.max(16, Math.round(focusedContent.height * 0.42) - 152)
                width: Math.min(340, focusedContent.width - 48)
                spacing: 15
                transformOrigin: Item.Center
                scale: root.magnified ? Math.min(1.5, (focusedContent.width - 16) / width) : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: 167
                    }
                }

                Rectangle {
                    id: avatarCircle

                    readonly property int avatarSize: Math.round(Math.min(192, Math.max(96, focusedContent.height * 0.22)))

                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: avatarSize
                    implicitHeight: avatarSize
                    radius: avatarSize / 2
                    // Nobody's picture: as in our Settings
                    color: avatarImage.visible ? "transparent" : "#E6E6E6"

                    Rectangle {
                        id: avatarMask
                        anchors.fill: parent
                        radius: width / 2
                        visible: false
                        layer.enabled: avatarImage.visible
                    }

                    Image {
                        id: avatarImage
                        anchors.fill: parent
                        visible: root.committed && root.avatarSource.length > 0 && status === Image.Ready
                        source: root.committed ? root.avatarSource : ""
                        cache: false
                        sourceSize: Qt.size(384, 384)
                        fillMode: Image.PreserveAspectCrop
                        smooth: true
                        asynchronous: true
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: avatarMask
                        }
                    }

                    FluentIcon {
                        anchors.centerIn: parent
                        visible: !avatarImage.visible
                        icon: "person-picture"
                        implicitSize: Math.round(avatarCircle.avatarSize * 0.7)
                        color: "#868686"
                    }
                }

                WText {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.displayName
                    color: Looks.darkColors.fg
                    font.pixelSize: 28
                    font.weight: Looks.font.weight.strong
                }

                // Windows 11 sign-in password box: 296x32 px (measured from lock-1.jpg), 4px radius, 2px bottom accent bar.
                Rectangle {
                    id: passwordInputWrapper

                    visible: !root.authBusy && !root.errorShown
                    Layout.topMargin: 10
                    Layout.alignment: Qt.AlignHCenter
                    color: Looks.tinted(passwordInput.activeFocus ? "#D91C1C1C" : "#B31F1F1F")
                    implicitWidth: Math.min(296, passwordGroup.width)
                    implicitHeight: 32
                    clip: true
                    border {
                        width: 1
                        color: "#33FFFFFF"
                    }
                    radius: Looks.radius.medium

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 10
                            rightMargin: 4
                            topMargin: 2
                            bottomMargin: 4
                        }
                        spacing: 2

                        WTextInput {
                            id: passwordInput

                            Layout.fillHeight: true
                            Layout.fillWidth: true
                            verticalAlignment: TextInput.AlignVCenter
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                            echoMode: passwordVisibilityButton.pressed ? TextInput.Normal : TextInput.Password
                            color: Looks.darkColors.fg
                            font.pixelSize: 14
                            font.weight: Looks.font.weight.regular
                            enabled: !root.authBusy

                            onActiveFocusChanged: {
                                if (passwordInput.activeFocus) {
                                    root.focusTries = 0;
                                    root.updateFocusRetry();
                                } else if (root.passwordView && root.canTakeFocus) {
                                    root.focusTries = 0;
                                    Qt.callLater(() => root.ensureFocus(false));
                                } else {
                                    root.updateFocusRetry();
                                }
                            }

                            WText {
                                anchors {
                                    left: parent.left
                                    verticalCenter: parent.verticalCenter
                                }
                                visible: passwordInput.text.length === 0
                                text: root.tr("Password")
                                font.pixelSize: 14
                                color: Looks.darkColors.fg
                                opacity: 0.72
                            }

                            onTextEdited: root.bumpIdleClear()
                            onAccepted: root.submitPassword()

                            Keys.onPressed: event => {
                                root.bumpIdleClear();
                                root.watchCapsLock(event);
                                if (event.key === Qt.Key_Escape) {
                                    if (passwordInput.text.length > 0)
                                        passwordInput.text = "";
                                    else
                                        root.returnToCurtain();
                                    event.accepted = true;
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.NoButton
                                cursorShape: Qt.IBeamCursor
                            }
                        }

                        PasswordBoxButton {
                            id: passwordVisibilityButton

                            visible: passwordInput.text.length > 0
                            enabled: !root.authBusy
                            glyphIcon: passwordVisibilityButton.pressed ? "eye-off" : "eye"
                        }

                        PasswordBoxButton {
                            id: submitButton

                            enabled: !root.authBusy && passwordInput.text.length > 0
                            glyphIcon: "arrow-right"
                            onClicked: root.submitPassword()
                        }
                    }

                    Rectangle {
                        anchors {
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                        }
                        height: passwordInput.activeFocus ? 2 : 1
                        color: passwordInput.activeFocus
                            ? Looks.colors.accent
                            : "#8BFFFFFF"
                    }
                }

                WText {
                    Layout.alignment: Qt.AlignHCenter
                    visible: passwordInputWrapper.visible && root.capsLock
                    text: root.tr("Caps Lock is on")
                    font.pixelSize: 14
                    color: Looks.darkColors.fg
                }

                // While it is checked
                Shape {
                    id: ring

                    Layout.topMargin: 6
                    Layout.alignment: Qt.AlignHCenter
                    visible: root.authBusy
                    implicitWidth: 32
                    implicitHeight: 32
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeColor: "#FFFFFF"
                        strokeWidth: 3
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap

                        PathAngleArc {
                            centerX: 16
                            centerY: 16
                            radiusX: 14
                            radiusY: 14
                            sweepAngle: 110
                        }
                    }

                    RotationAnimator on rotation {
                        running: ring.visible
                        from: 0
                        to: 360
                        duration: 1000
                        loops: Animation.Infinite
                    }
                }

                WText {
                    Layout.topMargin: 10
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    visible: root.errorShown && !root.authBusy
                    text: root.authError
                    font.pixelSize: 14
                    color: Looks.darkColors.fg
                }

                WButton {
                    id: errorOkButton

                    focusPolicy: Qt.TabFocus
                    Layout.topMargin: 6
                    Layout.alignment: Qt.AlignHCenter
                    visible: root.errorShown && !root.authBusy
                    implicitWidth: 120
                    implicitHeight: 32
                    colBackground: "#33FFFFFF"
                    colBackgroundHover: "#40FFFFFF"
                    colBackgroundActive: "#26FFFFFF"
                    onClicked: root.dismissError("")

                    // Whoever types on at once has already read it
                    Keys.onPressed: event => {
                        root.watchCapsLock(event);
                        if (event.key === Qt.Key_Escape)
                            root.returnToCurtain();
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
                            root.dismissError("");
                        else if (root.isPrintable(event))
                            root.dismissError(event.text);
                        else
                            return;
                        event.accepted = true;
                    }

                    contentItem: WText {
                        text: root.tr("OK")
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        font.pixelSize: 14
                        color: Looks.darkColors.fg
                    }

                    Rectangle {
                        visible: errorOkButton.activeFocus
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: Looks.radius.medium + 3
                        color: "transparent"
                        border.width: 2
                        border.color: "#FFFFFF"
                    }
                }
            }

            // The other accounts sign in on the screen of the display manager
            WSessionScreenTextButton {
                id: otherUserButton

                visible: Boolean(root.services.session?.canSwitchUser)
                anchors {
                    bottom: parent.bottom
                    left: parent.left
                    bottomMargin: 24
                    leftMargin: 24
                }
                implicitWidth: otherUserRow.implicitWidth + 24
                implicitHeight: 64
                focusRingRadius: Looks.radius.large
                focusPolicy: Qt.TabFocus
                colBackground: "transparent"
                colBackgroundHover: "#22FFFFFF"
                colBackgroundActive: "#14FFFFFF"
                onClicked: root.services.session.switchUser()

                contentItem: Item {
                    Row {
                        id: otherUserRow

                        anchors.verticalCenter: parent.verticalCenter
                        x: 12
                        spacing: 12

                        Rectangle {
                            width: 48
                            height: 48
                            radius: 24
                            color: "#E6E6E6"

                            FluentIcon {
                                anchors.centerIn: parent
                                icon: "person-picture"
                                implicitSize: 28
                                color: "#868686"
                            }
                        }
                        WText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.tr("Other user")
                            font.pixelSize: 15
                            color: Looks.darkColors.fg
                        }
                    }
                }
            }

            RowLayout {
                anchors {
                    bottom: parent.bottom
                    right: parent.right
                    bottomMargin: 24
                    rightMargin: 32
                }
                spacing: 8

                IconIndicator {
                    baseIcon: "wifi-1"
                    icon: WIcons.internetIcon
                }

                AccessibilityButton {
                    id: accessibilityButton
                }

                PowerButton {
                    id: lockPowerButton

                    focusPolicy: Qt.TabFocus
                    services: root.services
                }
            }
        }

        Item {
            id: unfocusedContent

            z: 3
            width: scrim.width
            height: scrim.height
            y: root.passwordView ? -height : 0
            opacity: root.passwordView || !root.asks ? 0 : 1
            visible: opacity > 0

            Behavior on y {
                NumberAnimation {
                    duration: 333
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.decelerate
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: 200
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: !root.passwordView
                onClicked: root.openPasswordView("")
            }

            Column {
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    top: parent.top
                    topMargin: Math.round(scrim.height * 0.11)
                }

                WText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: Looks.darkColors.fg
                    font.pixelSize: Math.round(Math.min(132, scrim.width * 0.13))
                    font.weight: Looks.font.weight.strong
                    text: root.formattedTime
                }

                WText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: Looks.darkColors.fg
                    font.pixelSize: 25
                    font.weight: Looks.font.weight.strong
                    text: root.formattedDate
                }
            }

            // Only cards we have something to say on
            Row {
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    bottom: parent.bottom
                    bottomMargin: 32
                }
                spacing: 11

                LockCard {
                    id: weatherCard

                    readonly property var parts: /^\s*(-?[\d.,]+)\s*(.*)$/.exec(String(root.services?.weather?.temp ?? "")) ?? []

                    visible: parts.length > 0
                    title: root.tr("Weather")
                    picture: WIcons.weatherPicture("clear_day", false)
                    heading: String(root.services?.weather?.city ?? "")

                    Image {
                        id: sky

                        anchors.verticalCenter: parent.verticalCenter
                        width: 44
                        height: 44
                        sourceSize: Qt.size(88, 88)
                        source: WIcons.weatherPicture(String(root.services?.weather?.icon ?? ""), WIcons.isNight)
                    }
                    WText {
                        id: degrees

                        anchors {
                            left: sky.right
                            leftMargin: 10
                            verticalCenter: parent.verticalCenter
                        }
                        text: weatherCard.parts[1] ?? ""
                        font.pixelSize: 26
                        font.weight: Looks.font.weight.strong
                        color: Looks.darkColors.fg
                    }
                    WText {
                        id: unit

                        anchors {
                            left: degrees.right
                            leftMargin: 1
                            top: degrees.top
                            topMargin: 3
                        }
                        text: weatherCard.parts[2] ?? ""
                        font.pixelSize: 12
                        color: Looks.darkColors.fg
                    }
                    WText {
                        anchors {
                            left: unit.right
                            leftMargin: 12
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                        }
                        horizontalAlignment: Text.AlignRight
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        text: String(root.services?.weather?.description ?? "")
                        font.pixelSize: 14
                        font.weight: Looks.font.weight.strong
                        color: Looks.darkColors.fg
                    }
                }

                LockCard {
                    visible: String(root.services?.media?.title ?? "") !== ""
                    title: root.tr("Media")
                    glyph: "music-note-2"
                    heading: String(root.services?.media?.title ?? "")

                    Image {
                        id: cover

                        anchors.verticalCenter: parent.verticalCenter
                        width: status === Image.Ready ? 48 : 0
                        height: 48
                        sourceSize: Qt.size(96, 96)
                        fillMode: Image.PreserveAspectCrop
                        source: String(root.services?.media?.artUrl ?? "")
                    }
                    WText {
                        anchors {
                            left: cover.right
                            leftMargin: cover.width > 0 ? 10 : 0
                            right: mediaKeys.left
                            rightMargin: 8
                            verticalCenter: parent.verticalCenter
                        }
                        elide: Text.ElideRight
                        text: String(root.services?.media?.artist ?? "")
                        font.pixelSize: 12
                        color: "#C5FFFFFF"
                    }
                    Row {
                        id: mediaKeys

                        anchors {
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                        }

                        PasswordBoxButton {
                            implicitWidth: 32
                            implicitHeight: 32
                            glyphIcon: "previous"
                            onClicked: root.services.media.previous()
                        }
                        PasswordBoxButton {
                            implicitWidth: 32
                            implicitHeight: 32
                            glyphIcon: root.services?.media?.playing ? "pause" : "play"
                            onClicked: root.services.media.playPause()
                        }
                        PasswordBoxButton {
                            implicitWidth: 32
                            implicitHeight: 32
                            glyphIcon: "next"
                            onClicked: root.services.media.next()
                        }
                    }
                }
            }

            RowLayout {
                anchors {
                    bottom: parent.bottom
                    right: parent.right
                    bottomMargin: 24
                    rightMargin: 32
                }
                spacing: 4

                IconIndicator {
                    baseIcon: "wifi-1"
                    icon: WIcons.internetIcon
                }

                Text {
                    readonly property var reserve: root.services?.power?.reserve ?? null

                    visible: Boolean(reserve?.on)
                    Layout.alignment: Qt.AlignVCenter
                    text: visible ? `${root.services.i18n.tr("Backup power")}: ${reserve.leftText}` : ""
                    color: reserve?.urgent || reserve?.ending ? "#ff99a4" : "#ffffff"
                    font.family: Looks.font.family.ui
                    font.pixelSize: 14
                }

                IconIndicator {
                    visible: Boolean(root.services?.power?.hasBattery)
                    baseIcon: WIcons.batteryIcon
                    icon: WIcons.batteryLevelIcon
                }
            }
        }
    }

    // 300x146, measured from a capture of 24H2 at 1920 px
    component LockCard: Rectangle {
        id: card

        required property string title
        property string picture: ""
        property string glyph: ""
        property string heading: ""
        default property alias body: cardBody.data

        width: Math.min(300, (root.width - 48) / 2)
        height: 146
        radius: Looks.radius.large
        color: Looks.tinted("#F2373737")

        Row {
            x: 16
            y: 16
            spacing: 6

            Image {
                visible: card.picture !== ""
                width: 16
                height: 16
                sourceSize: Qt.size(32, 32)
                source: card.picture
            }
            FluentIcon {
                visible: card.glyph !== ""
                icon: card.glyph !== "" ? card.glyph : "empty"
                genuine: true
                implicitSize: 16
                color: Looks.darkColors.fg
            }
            WText {
                text: card.title
                font.pixelSize: 12
                color: Looks.darkColors.fg
            }
        }
        WText {
            x: 26
            y: 48
            width: card.width - 52
            elide: Text.ElideRight
            text: card.heading
            font.pixelSize: 13
            font.weight: Looks.font.weight.strong
            color: Looks.darkColors.fg
        }
        Item {
            id: cardBody

            x: 26
            y: 70
            width: card.width - 52
            height: 58
        }
    }

    // What this screen can do by itself; the other entries of Windows are programs
    component AccessibilityButton: WSessionScreenTextButton {
        id: accessButton

        readonly property bool menuOpen: accessMenu.visible

        function closeMenu(): void {
            accessMenu.close();
        }

        implicitWidth: 40
        implicitHeight: 40
        focusRingRadius: Looks.radius.large
        focusPolicy: Qt.TabFocus
        colBackground: "transparent"
        colBackgroundHover: "#22FFFFFF"
        colBackgroundActive: "#14FFFFFF"
        onClicked: accessMenu.visible = !accessMenu.visible

        contentItem: Item {
            FluentIcon {
                anchors.centerIn: parent
                implicitSize: 20
                icon: "accessibility"
                genuine: true
                color: Looks.darkColors.fg
            }
        }

        WMenu {
            id: accessMenu

            focus: true
            x: (accessButton.width - implicitWidth) / 2
            y: -implicitHeight
            color: Looks.darkColors.bg1Base
            Component.onCompleted: accessMenu.backgroundPane.borderColor = Looks.darkColors.bg2Border
            delegate: WMenuItem {
                genuineIcon: true
                colForeground: Looks.darkColors.fg
                colForegroundToggled: Looks.darkColors.fg
                colBackground: "transparent"
                colBackgroundHover: "#0FFFFFFF"
                colBackgroundActive: "#0AFFFFFF"
            }

            Action {
                icon.name: "zoom-in"
                text: root.tr("Magnifier")
                checked: root.magnified
                onTriggered: root.magnified = !root.magnified
            }
            Action {
                icon.name: "dark-theme"
                text: root.tr("High contrast")
                checked: root.highContrast
                onTriggered: root.highContrast = !root.highContrast
            }
        }
    }

    component IconIndicator: Item {
        id: iconIndicator

        required property string baseIcon
        required property string icon

        implicitWidth: 40
        implicitHeight: 40

        FluentIcon {
            anchors.centerIn: parent
            icon: iconIndicator.baseIcon
            color: Looks.darkColors.inactiveIcon
            implicitSize: 20

            FluentIcon {
                anchors.fill: parent
                icon: iconIndicator.icon
                color: Looks.darkColors.fg
            }
        }
    }

    component PasswordBoxButton: WButton {
        id: pwBoxBtn

        required property string glyphIcon

        // The field takes the focus back at once, and a button that loses it drops its click
        focusPolicy: Qt.TabFocus

        implicitWidth: 28
        implicitHeight: 24
        horizontalPadding: 0
        verticalPadding: 0
        colBackground: "transparent"
        colBackgroundHover: "#22FFFFFF"
        colBackgroundActive: "#14FFFFFF"
        colForeground: Looks.darkColors.fg
        colForegroundDisabled: "#66FFFFFF"

        contentItem: Item {
            FluentIcon {
                anchors.centerIn: parent
                icon: pwBoxBtn.glyphIcon
                genuine: true
                color: pwBoxBtn.fgColor
                implicitSize: 16
            }
        }
    }
}
