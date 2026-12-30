// SPDX-License-Identifier: GPL-3.0-or-later
//
// Windows 11 style SDDM Qt 6 login screen for muda.
// Visual layout matches prototype/profiles/slots/lock/windows/Surface.qml
// without any proprietary assets (pure QML geometry, free Selawik/Inter font,
// optional user-supplied background path in theme.conf).
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

Login {
    id: root

    onLoginRefused: {
        pwdField.text = "";
        pwdField.forceActiveFocus();
    }

    color: "#0b1526"

    uiFont: root.cfgStr("fontFamily", "Selawik")
    readonly property color accentColor: root.cfgStr("accent", "#4cc2ff")
    readonly property string backgroundPath: root.cfgStr("background", "")
    readonly property real effW: Math.max(320, root.width > 0 ? root.width : 1280)
    readonly property real effH: Math.max(360, root.height > 0 ? root.height : 800)

    property bool passwordView: !root.cfgBool("startOnCurtain", false)
    property bool showPowerMenu: false
    property bool showSessionMenu: false
    property bool editingUser: false
    property int sessionMenuIdx: 0
    property int powerMenuIdx: -1

    readonly property var powerActions: [
        { label: root.tr("Sleep"), can: Boolean(root.sddmRef?.canSuspend), run: () => { if (root.sddmRef) root.sddmRef.suspend(); } },
        { label: root.tr("Restart"), can: Boolean(root.sddmRef?.canReboot), run: () => { if (root.sddmRef) root.sddmRef.reboot(); } },
        { label: root.tr("Shut down"), can: Boolean(root.sddmRef?.canPowerOff), run: () => { if (root.sddmRef) root.sddmRef.powerOff(); } }
    ]

    function firstEnabledPowerIdx(): int {
        for (let i = 0; i < root.powerActions.length; ++i) {
            if (root.powerActions[i].can)
                return i;
        }
        return -1;
    }

    function stepEnabledPowerIdx(fromIdx: int, step: int): int {
        const n = root.powerActions.length;
        if (n === 0)
            return -1;
        const start = fromIdx < 0 ? (step > 0 ? -1 : 0) : fromIdx;
        for (let k = 1; k <= n; ++k) {
            const idx = ((start + step * k) % n + n) % n;
            if (root.powerActions[idx].can)
                return idx;
        }
        return -1;
    }

    function openPasswordView(): void {
        root.passwordView = true;
        root.showPowerMenu = false;
        root.showSessionMenu = false;
        if (root.currentUser === "") {
            root.editingUser = true;
            userField.forceActiveFocus();
        } else {
            pwdField.forceActiveFocus();
        }
    }

    function selectUser(idx: int, name: string): void {
        const changed = name !== root.currentUser;
        root.userIdx = idx;
        root.currentUser = name;
        root.editingUser = false;
        if (changed) {
            pwdField.text = "";
            root.errorText = "";
        }
        root.showPowerMenu = false;
        root.showSessionMenu = false;
        pwdField.forceActiveFocus();
    }

    function commitCustomUser(): void {
        const trimmed = userField.text.trim();
        if (trimmed !== root.currentUser) {
            pwdField.text = "";
            root.errorText = "";
        }
        root.currentUser = trimmed;
        root.editingUser = false;
        pwdField.forceActiveFocus();
    }

    function openSessionMenu(): void {
        if (root.sessions.count <= 0)
            return;
        root.showPowerMenu = false;
        root.sessionMenuIdx = Math.max(0, Math.min(root.sessionIdx, root.sessions.count - 1));
        root.showSessionMenu = true;
        sessionFlyout.forceActiveFocus();
    }

    function openPowerMenu(): void {
        root.showSessionMenu = false;
        root.powerMenuIdx = root.firstEnabledPowerIdx();
        root.showPowerMenu = true;
        powerFlyout.forceActiveFocus();
    }

    function moveFocus(step: int, anchor: Item): void {
        root.showPowerMenu = false;
        root.showSessionMenu = false;
        const targets = [];
        targets.push(root.editingUser ? userField : pwdField);
        if (!root.editingUser)
            targets.push(userNameBtn);
        if (root.users.count > 1)
            targets.push(userListBox);
        if (root.sessions.count > 0)
            targets.push(sessionBtn);
        if (root.kbShortName !== "")
            targets.push(kbBtn);
        targets.push(powerBtn);

        let idx = -1;
        for (let i = 0; i < targets.length; ++i) {
            const candidate = targets[i] as Item;
            if ((anchor && candidate === anchor) || (!anchor && candidate.activeFocus)) {
                idx = i;
                break;
            }
        }
        const nextIdx = idx < 0 ? 0 : ((idx + step) % targets.length + targets.length) % targets.length;
        const nextTarget = targets[nextIdx] as Item;
        nextTarget.forceActiveFocus();
    }

    function submitLogin(): void {
        const who = (root.editingUser ? userField.text : root.currentUser).trim();
        if (who === "") {
            root.editingUser = true;
            userField.forceActiveFocus();
            return;
        }
        root.currentUser = who;
        root.editingUser = false;
        root.showPowerMenu = false;
        root.showSessionMenu = false;
        root.signIn(pwdField.text);
    }

    Component.onCompleted: {
        root.chooseFirstUser();
        if (root.passwordView)
            root.openPasswordView();
        else
            root.forceActiveFocus();
    }

    Keys.onPressed: event => {
        if (!root.passwordView) {
            if (event.key === Qt.Key_Shift || event.key === Qt.Key_Control || event.key === Qt.Key_Alt || event.key === Qt.Key_Meta)
                return;
            root.openPasswordView();
            event.accepted = true;
        }
    }

    // Backdrop: subtle Fluent-inspired deep blue gradient + optional custom wallpaper
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#0b172a" }
            GradientStop { position: 0.55; color: "#13294b" }
            GradientStop { position: 1.0; color: "#0a1120" }
        }
    }

    Image {
        anchors.fill: parent
        visible: root.backgroundPath !== ""
        source: root.backgroundPath !== "" ? Qt.resolvedUrl(root.backgroundPath) : ""
        fillMode: Image.PreserveAspectCrop
    }

    // Soft scrim darkening on sign-in view
    Rectangle {
        anchors.fill: parent
        color: root.passwordView ? Qt.rgba(0, 0, 0, 0.48) : Qt.rgba(0, 0, 0, 0.18)
        Behavior on color { ColorAnimation { duration: 180 } }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (!root.passwordView) {
                    root.openPasswordView();
                } else {
                    root.showPowerMenu = false;
                    root.showSessionMenu = false;
                    pwdField.forceActiveFocus();
                }
            }
        }
    }

    // ---- Stage 1: Curtain view (hero clock + date) ----
    Item {
        anchors.fill: parent
        visible: !root.passwordView

        Column {
            anchors {
                horizontalCenter: parent.horizontalCenter
                top: parent.top
                topMargin: Math.round(root.effH * 0.12)
            }
            spacing: 6

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: root.timeText
                color: "#ffffff"
                font {
                    family: root.uiFont
                    pixelSize: Math.round(Math.min(132, Math.max(58, root.effW * 0.095)))
                    weight: Font.DemiBold
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: root.dateText
                color: "#eef3fa"
                font {
                    family: root.uiFont
                    pixelSize: Math.round(Math.min(26, Math.max(15, root.effW * 0.02)))
                    weight: Font.Medium
                }
            }
        }

        Text {
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 44
            }
            textFormat: Text.PlainText
            text: root.tr("Click or press any key to sign in")
            color: Qt.rgba(1, 1, 1, 0.72)
            font {
                family: root.uiFont
                pixelSize: 13
            }
        }
    }

    // ---- Stage 2: Sign-in view ----
    Item {
        anchors.fill: parent
        visible: root.passwordView

        ColumnLayout {
            id: signInCol

            anchors.centerIn: parent
            width: Math.min(340, root.effW - 48)
            spacing: 14

            // Circular user avatar (user picture when available, pure QML silhouette fallback)
            Rectangle {
                id: avatarRing
                readonly property int avatarSize: Math.round(Math.min(168, Math.max(92, root.effH * 0.17)))

                Layout.alignment: Qt.AlignHCenter
                implicitWidth: avatarSize
                implicitHeight: avatarSize
                radius: avatarSize / 2
                color: Qt.rgba(1, 1, 1, 0.14)
                border {
                    width: 1
                    color: Qt.rgba(1, 1, 1, 0.24)
                }
                clip: true

                Rectangle {
                    id: avatarMask
                    anchors.fill: parent
                    radius: width / 2
                    visible: false
                    layer.enabled: true
                }

                Image {
                    id: avatarPhoto
                    anchors.fill: parent
                    visible: root.resolvedAvatar !== "" && status === Image.Ready
                    source: root.resolvedAvatar !== "" ? Qt.resolvedUrl(root.resolvedAvatar) : ""
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: avatarMask
                    }
                }

                Rectangle {
                    visible: !avatarPhoto.visible
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.round(parent.height * 0.21)
                    width: Math.round(parent.width * 0.28)
                    height: width
                    radius: width / 2
                    color: Qt.rgba(1, 1, 1, 0.90)
                }

                Rectangle {
                    visible: !avatarPhoto.visible
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.round(parent.height * 0.54)
                    width: Math.round(parent.width * 0.52)
                    height: Math.round(parent.height * 0.28)
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.90)
                }
            }

            // Username label (click or press Enter when focused to edit custom/hidden username)
            Item {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                implicitHeight: 38

                Rectangle {
                    id: userNameBtn
                    visible: !root.editingUser
                    anchors.centerIn: parent
                    width: Math.min(signInCol.width, userNameTxt.implicitWidth + 24)
                    height: 36
                    radius: 4
                    color: userNameBtn.activeFocus ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                    border {
                        width: userNameBtn.activeFocus ? 2 : 0
                        color: root.accentColor
                    }

                    Text {
                        id: userNameTxt
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: root.resolvedDisplayName
                        color: "#ffffff"
                        font {
                            family: root.uiFont
                            pixelSize: 26
                            weight: Font.DemiBold
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.editingUser = true;
                            userField.text = root.currentUser;
                            userField.forceActiveFocus();
                            userField.selectAll();
                        }
                    }

                    Keys.onTabPressed: event => {
                        root.moveFocus(1, userNameBtn);
                        event.accepted = true;
                    }
                    Keys.onBacktabPressed: event => {
                        root.moveFocus(-1, userNameBtn);
                        event.accepted = true;
                    }
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                            root.editingUser = true;
                            userField.text = root.currentUser;
                            userField.forceActiveFocus();
                            userField.selectAll();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Escape) {
                            pwdField.forceActiveFocus();
                            event.accepted = true;
                        }
                    }
                }

                Rectangle {
                    visible: root.editingUser
                    anchors.centerIn: parent
                    width: Math.min(296, signInCol.width)
                    height: 36
                    radius: 4
                    color: Qt.rgba(0.14, 0.15, 0.18, 0.92)
                    border {
                        width: 1
                        color: root.accentColor
                    }

                    TextInput {
                        id: userField
                        anchors {
                            fill: parent
                            leftMargin: 10
                            rightMargin: 10
                        }
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#ffffff"
                        font { family: root.uiFont; pixelSize: 15 }
                        onTextEdited: {
                            pwdField.text = "";
                            root.errorText = "";
                        }
                        onAccepted: root.commitCustomUser()
                        Keys.onTabPressed: event => {
                            root.commitCustomUser();
                            event.accepted = true;
                        }
                        Keys.onBacktabPressed: event => {
                            root.commitCustomUser();
                            event.accepted = true;
                        }
                        Keys.onEscapePressed: {
                            root.editingUser = false;
                            pwdField.forceActiveFocus();
                        }
                    }
                }
            }

            // Fluent password input pill with bottom accent indicator
            Rectangle {
                id: pwdBox

                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 6
                implicitWidth: Math.min(296, signInCol.width)
                implicitHeight: 38
                radius: 4
                clip: true
                color: pwdField.activeFocus ? Qt.rgba(0.13, 0.14, 0.17, 0.94) : Qt.rgba(0.18, 0.19, 0.22, 0.80)
                border {
                    width: 1
                    color: Qt.rgba(1, 1, 1, 0.22)
                }

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 10
                        rightMargin: 4
                        topMargin: 4
                        bottomMargin: 6
                    }
                    spacing: 4

                    TextInput {
                        id: pwdField

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        enabled: !root.busy && !root.loggedIn
                        echoMode: revealBtn.pressed ? TextInput.Normal : TextInput.Password
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                        color: "#ffffff"
                        selectionColor: root.accentColor
                        selectedTextColor: "#000000"
                        font {
                            family: root.uiFont
                            pixelSize: 14
                        }

                        Text {
                            anchors {
                                left: parent.left
                                verticalCenter: parent.verticalCenter
                            }
                            visible: pwdField.text.length === 0
                            textFormat: Text.PlainText
                            text: root.tr("Password")
                            color: Qt.rgba(1, 1, 1, 0.65)
                            font { family: root.uiFont; pixelSize: 14 }
                        }

                        onTextEdited: root.errorText = ""
                        onAccepted: root.submitLogin()

                        Keys.onTabPressed: event => {
                            root.moveFocus(1, pwdField);
                            event.accepted = true;
                        }
                        Keys.onBacktabPressed: event => {
                            root.moveFocus(-1, pwdField);
                            event.accepted = true;
                        }
                        Keys.onEscapePressed: {
                            if (pwdField.text.length > 0)
                                pwdField.text = "";
                            else if (root.showPowerMenu || root.showSessionMenu) {
                                root.showPowerMenu = false;
                                root.showSessionMenu = false;
                            } else {
                                root.passwordView = false;
                                root.forceActiveFocus();
                            }
                        }
                    }

                    // Hold to reveal password
                    Rectangle {
                        id: revealBtn
                        property bool pressed: revealArea.pressed
                        visible: pwdField.text.length > 0
                        implicitWidth: 28
                        implicitHeight: 24
                        radius: 3
                        color: revealArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"

                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            sourceSize: Qt.size(32, 32)
                            smooth: true
                            source: Qt.resolvedUrl(revealBtn.pressed ? "icons/eye.svg" : "icons/eye-off.svg")
                        }

                        MouseArea {
                            id: revealArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                        }
                    }

                    // Submit arrow button
                    Rectangle {
                        implicitWidth: 28
                        implicitHeight: 24
                        radius: 3
                        color: submitArea.pressed ? Qt.rgba(1, 1, 1, 0.22) : submitArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"

                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            sourceSize: Qt.size(32, 32)
                            smooth: true
                            source: Qt.resolvedUrl("icons/arrow-right.svg")
                        }

                        MouseArea {
                            id: submitArea
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !root.busy && !root.loggedIn
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.submitLogin()
                        }
                    }
                }

                Rectangle {
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }
                    height: 2
                    color: pwdField.activeFocus ? root.accentColor : Qt.rgba(1, 1, 1, 0.28)
                }
            }

            // Busy progress bar (runs strictly while authenticating; 0 Hz at idle)
            Item {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: pwdBox.implicitWidth
                implicitHeight: 3
                visible: root.busy
                clip: true

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(1, 1, 1, 0.18)
                    radius: 1.5
                }

                Rectangle {
                    id: busyBar
                    width: Math.round(parent.width * 0.35)
                    height: parent.height
                    radius: 1.5
                    color: root.accentColor

                    NumberAnimation on x {
                        running: root.visible && root.busy
                        from: -busyBar.width
                        to: pwdBox.implicitWidth
                        duration: 900
                        loops: Animation.Infinite
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: root.busy || root.errorText !== "" || Boolean(root.keyboardRef?.capsLock)
                textFormat: Text.PlainText
                text: root.busy
                    ? root.tr("Signing in...")
                    : (root.errorText !== "" ? root.errorText : root.tr("Caps Lock is on"))
                color: root.errorText !== "" ? "#ff99a4" : Qt.rgba(1, 1, 1, 0.85)
                font { family: root.uiFont; pixelSize: 13 }
            }
        }

        // Bottom-left user list (shown when multiple users exist; keyboard-navigable)
        Rectangle {
            id: userListBox
            property int highlightedIdx: root.userIdx

            visible: root.users.count > 1
            anchors {
                left: parent.left
                bottom: parent.bottom
                leftMargin: 24
                bottomMargin: 20
            }
            width: userListCol.implicitWidth + 8
            height: userListCol.implicitHeight + 8
            radius: 6
            color: "transparent"
            border {
                width: userListBox.activeFocus ? 2 : 0
                color: root.accentColor
            }

            onActiveFocusChanged: {
                if (activeFocus)
                    highlightedIdx = Math.max(0, Math.min(root.userIdx, root.users.count - 1));
            }

            Keys.onTabPressed: event => {
                root.moveFocus(1, userListBox);
                event.accepted = true;
            }
            Keys.onBacktabPressed: event => {
                root.moveFocus(-1, userListBox);
                event.accepted = true;
            }
            Keys.onPressed: event => {
                if (root.users.count <= 0)
                    return;
                if (event.key === Qt.Key_Up || event.key === Qt.Key_Left) {
                    userListBox.highlightedIdx = (userListBox.highlightedIdx - 1 + root.users.count) % root.users.count;
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Right) {
                    userListBox.highlightedIdx = (userListBox.highlightedIdx + 1) % root.users.count;
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    root.selectUser(userListBox.highlightedIdx, root.userNameAt(userListBox.highlightedIdx));
                    event.accepted = true;
                } else if (event.key === Qt.Key_Escape) {
                    pwdField.forceActiveFocus();
                    event.accepted = true;
                }
            }

            Column {
                id: userListCol
                anchors {
                    fill: parent
                    margins: 4
                }
                spacing: 4

                Repeater {
                    model: root.userModelRef

                    Rectangle {
                        required property string name
                        required property int index

                        readonly property bool selected: name === root.currentUser
                        readonly property bool focusedRow: userListBox.activeFocus && index === userListBox.highlightedIdx
                        width: Math.max(150, userRowLabel.implicitWidth + 36)
                        height: 36
                        radius: 4
                        color: focusedRow
                            ? Qt.rgba(1, 1, 1, 0.24)
                            : selected
                                ? Qt.rgba(1, 1, 1, 0.18)
                                : (uArea.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent")

                        Text {
                            id: userRowLabel
                            anchors {
                                verticalCenter: parent.verticalCenter
                                left: parent.left
                                leftMargin: 12
                            }
                            textFormat: Text.PlainText
                            text: parent.name
                            color: "#ffffff"
                            font {
                                family: root.uiFont
                                pixelSize: 14
                                weight: parent.selected ? Font.DemiBold : Font.Normal
                            }
                        }

                        MouseArea {
                            id: uArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectUser(parent.index, parent.name)
                        }
                    }
                }
            }
        }

        // Bottom-right controls: Session, Keyboard layout, Power menu
        Row {
            id: bottomRightRow
            anchors {
                right: parent.right
                bottom: parent.bottom
                rightMargin: 28
                bottomMargin: 24
            }
            spacing: 8

            // Session picker button
            Rectangle {
                id: sessionBtn
                visible: root.sessions.count > 0
                width: Math.max(88, sessBtnLabel.implicitWidth + 24)
                height: 36
                radius: 4
                color: sessArea.containsMouse || root.showSessionMenu || sessionBtn.activeFocus
                    ? Qt.rgba(1, 1, 1, 0.16)
                    : Qt.rgba(1, 1, 1, 0.06)
                border {
                    width: sessionBtn.activeFocus ? 2 : 0
                    color: root.accentColor
                }

                Text {
                    id: sessBtnLabel
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: root.currentSessionName
                    color: "#ffffff"
                    font { family: root.uiFont; pixelSize: 13 }
                }

                MouseArea {
                    id: sessArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.showSessionMenu) {
                            root.showSessionMenu = false;
                            pwdField.forceActiveFocus();
                        } else {
                            root.openSessionMenu();
                        }
                    }
                }

                Keys.onTabPressed: event => {
                    root.moveFocus(1, sessionBtn);
                    event.accepted = true;
                }
                Keys.onBacktabPressed: event => {
                    root.moveFocus(-1, sessionBtn);
                    event.accepted = true;
                }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                        || event.key === Qt.Key_Space || event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                        root.openSessionMenu();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        root.showSessionMenu = false;
                        pwdField.forceActiveFocus();
                        event.accepted = true;
                    }
                }
            }

            // Keyboard layout button
            Rectangle {
                id: kbBtn
                visible: root.kbShortName !== ""
                width: Math.max(44, kbBtnLabel.implicitWidth + 18)
                height: 36
                radius: 4
                color: kbArea.containsMouse || kbBtn.activeFocus
                    ? Qt.rgba(1, 1, 1, 0.16)
                    : Qt.rgba(1, 1, 1, 0.06)
                border {
                    width: kbBtn.activeFocus ? 2 : 0
                    color: root.accentColor
                }

                Text {
                    id: kbBtnLabel
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: root.kbShortName
                    color: "#ffffff"
                    font { family: root.uiFont; pixelSize: 13 }
                }

                MouseArea {
                    id: kbArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.cycleKeyboardLayout()
                }

                Keys.onTabPressed: event => {
                    root.moveFocus(1, kbBtn);
                    event.accepted = true;
                }
                Keys.onBacktabPressed: event => {
                    root.moveFocus(-1, kbBtn);
                    event.accepted = true;
                }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        root.cycleKeyboardLayout();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        pwdField.forceActiveFocus();
                        event.accepted = true;
                    }
                }
            }

            // Power menu button
            Rectangle {
                id: powerBtn
                width: 40
                height: 36
                radius: 4
                color: pwrArea.containsMouse || root.showPowerMenu || powerBtn.activeFocus
                    ? Qt.rgba(1, 1, 1, 0.16)
                    : Qt.rgba(1, 1, 1, 0.06)
                border {
                    width: powerBtn.activeFocus ? 2 : 0
                    color: root.accentColor
                }

                Image {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    sourceSize: Qt.size(36, 36)
                    smooth: true
                    source: Qt.resolvedUrl("icons/power.svg")
                }

                MouseArea {
                    id: pwrArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.showPowerMenu) {
                            root.showPowerMenu = false;
                            pwdField.forceActiveFocus();
                        } else {
                            root.openPowerMenu();
                        }
                    }
                }

                Keys.onTabPressed: event => {
                    root.moveFocus(1, powerBtn);
                    event.accepted = true;
                }
                Keys.onBacktabPressed: event => {
                    root.moveFocus(-1, powerBtn);
                    event.accepted = true;
                }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                        || event.key === Qt.Key_Space || event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                        root.openPowerMenu();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        root.showPowerMenu = false;
                        pwdField.forceActiveFocus();
                        event.accepted = true;
                    }
                }
            }
        }

        // Session dropdown flyout (keyboard + mouse)
        Rectangle {
            id: sessionFlyout
            visible: root.showSessionMenu && root.sessions.count > 0
            anchors {
                right: bottomRightRow.right
                bottom: bottomRightRow.top
                bottomMargin: 8
            }
            width: Math.max(180, sessListCol.implicitWidth + 16)
            height: sessListCol.implicitHeight + 12
            radius: 6
            color: Qt.rgba(0.14, 0.15, 0.18, 0.96)
            border { width: 1; color: Qt.rgba(1, 1, 1, 0.16) }

            Keys.onTabPressed: event => {
                root.showSessionMenu = false;
                root.moveFocus(1, sessionBtn);
                event.accepted = true;
            }
            Keys.onBacktabPressed: event => {
                root.showSessionMenu = false;
                root.moveFocus(-1, sessionBtn);
                event.accepted = true;
            }
            Keys.onPressed: event => {
                if (root.sessions.count <= 0)
                    return;
                if (event.key === Qt.Key_Up || event.key === Qt.Key_Left) {
                    root.sessionMenuIdx = (root.sessionMenuIdx - 1 + root.sessions.count) % root.sessions.count;
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Right) {
                    root.sessionMenuIdx = (root.sessionMenuIdx + 1) % root.sessions.count;
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    root.sessionIdx = root.sessionMenuIdx;
                    root.showSessionMenu = false;
                    pwdField.forceActiveFocus();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Escape) {
                    root.showSessionMenu = false;
                    sessionBtn.forceActiveFocus();
                    event.accepted = true;
                }
            }

            Column {
                id: sessListCol
                anchors {
                    fill: parent
                    margins: 6
                }
                spacing: 2

                Repeater {
                    model: root.sessionModelRef

                    Rectangle {
                        required property string name
                        required property int index

                        readonly property bool highlighted: index === root.sessionMenuIdx
                        width: Math.max(168, sItemTxt.implicitWidth + 24)
                        height: 32
                        radius: 4
                        color: highlighted
                            ? Qt.rgba(1, 1, 1, 0.22)
                            : index === root.sessionIdx
                                ? Qt.rgba(1, 1, 1, 0.12)
                                : "transparent"
                        border {
                            width: highlighted && sessionFlyout.activeFocus ? 1 : 0
                            color: root.accentColor
                        }

                        Text {
                            id: sItemTxt
                            anchors {
                                verticalCenter: parent.verticalCenter
                                left: parent.left
                                leftMargin: 10
                            }
                            textFormat: Text.PlainText
                            text: parent.name
                            color: "#ffffff"
                            font {
                                family: root.uiFont
                                pixelSize: 13
                                weight: parent.index === root.sessionIdx ? Font.DemiBold : Font.Normal
                            }
                        }

                        MouseArea {
                            id: sItemArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.sessionMenuIdx = parent.index
                            onClicked: {
                                root.sessionIdx = parent.index;
                                root.showSessionMenu = false;
                                pwdField.forceActiveFocus();
                            }
                        }
                    }
                }
            }
        }

        // Power dropdown flyout (keyboard + mouse)
        Rectangle {
            id: powerFlyout
            visible: root.showPowerMenu
            anchors {
                right: bottomRightRow.right
                bottom: bottomRightRow.top
                bottomMargin: 8
            }
            width: 156
            height: pwrMenuCol.implicitHeight + 12
            radius: 6
            color: Qt.rgba(0.14, 0.15, 0.18, 0.96)
            border { width: 1; color: Qt.rgba(1, 1, 1, 0.16) }

            Keys.onTabPressed: event => {
                root.showPowerMenu = false;
                root.moveFocus(1, powerBtn);
                event.accepted = true;
            }
            Keys.onBacktabPressed: event => {
                root.showPowerMenu = false;
                root.moveFocus(-1, powerBtn);
                event.accepted = true;
            }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Up || event.key === Qt.Key_Left) {
                    root.powerMenuIdx = root.stepEnabledPowerIdx(root.powerMenuIdx, -1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Right) {
                    root.powerMenuIdx = root.stepEnabledPowerIdx(root.powerMenuIdx, 1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    if (root.powerMenuIdx >= 0 && root.powerMenuIdx < root.powerActions.length) {
                        const act = root.powerActions[root.powerMenuIdx];
                        if (act && act.can) {
                            root.showPowerMenu = false;
                            act.run();
                        }
                    }
                    event.accepted = true;
                } else if (event.key === Qt.Key_Escape) {
                    root.showPowerMenu = false;
                    powerBtn.forceActiveFocus();
                    event.accepted = true;
                }
            }

            Column {
                id: pwrMenuCol
                anchors {
                    fill: parent
                    margins: 6
                }
                spacing: 2

                Repeater {
                    model: root.powerActions

                    Rectangle {
                        required property var modelData
                        required property int index

                        readonly property bool highlighted: modelData.can && index === root.powerMenuIdx
                        width: parent.width
                        height: 32
                        radius: 4
                        color: highlighted ? Qt.rgba(1, 1, 1, 0.18) : "transparent"
                        border {
                            width: highlighted && powerFlyout.activeFocus ? 1 : 0
                            color: root.accentColor
                        }

                        Text {
                            anchors {
                                verticalCenter: parent.verticalCenter
                                left: parent.left
                                leftMargin: 12
                            }
                            textFormat: Text.PlainText
                            text: parent.modelData.label
                            color: parent.modelData.can ? "#ffffff" : Qt.rgba(1, 1, 1, 0.35)
                            font { family: root.uiFont; pixelSize: 13 }
                        }

                        MouseArea {
                            id: pItemArea
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: parent.modelData.can
                            cursorShape: parent.modelData.can ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onEntered: {
                                if (parent.modelData.can)
                                    root.powerMenuIdx = parent.index;
                            }
                            onClicked: {
                                root.showPowerMenu = false;
                                parent.modelData.run();
                            }
                        }
                    }
                }
            }
        }
    }
}
