// SPDX-License-Identifier: GPL-3.0-or-later
// From: https://github.com/end-4/dots-hyprland (modules/waffle/lock/WaffleLock.qml), GPL-3.0
//
// What the lock and the sign-in of this style show alike. Surface.qml gives it the services of the shell, login/windows
// those of SDDM, over links to this file, Press.qml and Flyout.qml. The sign-in has no Quickshell: only Qt in here.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes

FocusScope {
    id: root

    property bool shown: true
    property string picture: ""
    property string family: "Selawik"
    property int letters: 14
    property color accent: "#4CC2FF"
    property color fieldIdle: "#B31F1F1F"
    property color fieldUsed: "#D91C1C1C"
    property color menuGround: "#2C2C2C"
    property real pace: 1
    property var tr: text => text

    property bool clockShown: true
    property string time: ""
    property string date: ""
    property string name: ""
    property string avatar: ""
    property bool busy: false
    property string error: ""
    property bool emptyAllowed: false
    property string keyWords: ""
    property var capsLight: undefined // undefined: nobody tells it, the letters do

    property bool asksName: false
    readonly property string typedName: nameBox.input.text.trim()
    property var others: [] // [{ name, picture, chosen }]
    property var buttons: [] // [{ text(), sign, hint, entries(), run }]
    property var power: [] // [{ sign, text, run }]
    property Component cards: null
    property Component signs: null
    property Component clockSigns: null

    signal entered(password: string)
    signal otherChosen(index: int)

    property bool passwordView: false
    property bool errorShown: false
    property bool capsGuess: false
    property bool magnified: false
    property bool highContrast: false
    property Flyout menu: null
    readonly property bool menuOpen: root.menu?.visible ?? false
    readonly property bool hasKeys: !root.passwordView ? clockKeys.activeFocus
        : root.activeFocus && root.Window.activeFocusItem !== root && !clockKeys.activeFocus

    readonly property list<real> easeIn: [0, 1, 1, 1, 1, 1]
    readonly property list<real> decelerate: [0.1, 0.9, 0.2, 1, 1, 1]

    function takeFocus(): void {
        const place = !root.passwordView ? clockKeys
            : root.errorShown ? okButton
            : root.asksName && root.typedName === "" ? nameBox.input : passwordBox.input;
        place.forceActiveFocus();
    }

    function typeIn(text: string): void {
        root.passwordView = true;
        root.errorShown = false;
        root.takeFocus();
        const input = root.asksName && root.typedName === "" ? nameBox.input : passwordBox.input;
        if (text !== "" && !root.busy)
            input.insert(input.cursorPosition, text);
        root.stayAwake();
    }

    function wipe(field: TextInput): void {
        field.clear();
        field.text = " ";
        field.text = "";
    }

    function leave(): void {
        if (!root.passwordView || root.busy)
            return;
        root.wipe(passwordBox.input);
        root.errorShown = false;
        root.menu?.close();
        root.passwordView = false;
        root.takeFocus();
    }

    function submit(): void {
        if (root.busy || (passwordBox.input.text === "" && !root.emptyAllowed))
            return;
        if (root.asksName && root.typedName === "")
            return root.takeFocus();
        const password = passwordBox.input.text;
        root.wipe(passwordBox.input);
        root.entered(password);
    }

    function forget(): void {
        root.wipe(passwordBox.input);
        root.errorShown = false;
        root.takeFocus();
    }

    function stayAwake(): void {
        if (root.passwordView && !root.busy)
            idle.restart();
        else
            idle.stop();
    }

    function isPrintable(event: var): bool {
        return !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            && event.text.length > 0
            && !/[\x00-\x1f\x7f]/.test(event.text);
    }

    function guessCaps(event: var): void {
        if (event.text.length === 1 && event.text.toLowerCase() !== event.text.toUpperCase())
            root.capsGuess = (event.text === event.text.toUpperCase()) !== Boolean(event.modifiers & Qt.ShiftModifier);
    }

    onErrorChanged: root.errorShown = root.passwordView && root.error !== ""
    onErrorShownChanged: Qt.callLater(root.takeFocus)
    onBusyChanged: {
        root.stayAwake();
        if (!root.busy)
            Qt.callLater(root.takeFocus);
    }
    onAsksNameChanged: Qt.callLater(root.takeFocus)

    Keys.onPressed: event => {
        if (event.key === Qt.Key_CapsLock)
            root.capsGuess = !root.capsGuess;
        if ([Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_CapsLock, Qt.Key_NumLock].includes(event.key))
            return;
        root.guessCaps(event);
        root.stayAwake();
        if (event.key === Qt.Key_Escape) {
            if (!root.passwordView || event.modifiers !== Qt.NoModifier)
                return;
            if (passwordBox.input.text !== "")
                root.wipe(passwordBox.input);
            else
                root.leave();
        } else if (!root.passwordView) {
            // The space that wakes the screen is no part of the password
            root.typeIn(root.isPrintable(event) && event.key !== Qt.Key_Space ? event.text : "");
        } else if (root.isPrintable(event) && !root.busy) {
            root.typeIn(event.text);
        } else {
            return;
        }
        event.accepted = true;
    }

    Timer {
        id: idle

        interval: 30000
        onTriggered: root.leave()
    }

    component Words: Text {
        color: "#FFFFFF"
        textFormat: Text.PlainText
        renderType: Text.NativeRendering
        verticalAlignment: Text.AlignVCenter
        font.family: root.family
        font.pixelSize: root.letters
        font.variableAxes: ({ "wdth": 87.5 })
    }

    component Person: Rectangle {
        id: person

        property string picture: ""

        implicitHeight: implicitWidth
        radius: width / 2
        color: face.visible ? "transparent" : "#E6E6E6"

        Rectangle {
            id: round

            anchors.fill: parent
            radius: width / 2
            visible: false
            layer.enabled: face.visible
        }
        Image {
            id: face

            anchors.fill: parent
            visible: status === Image.Ready
            source: root.shown ? person.picture : ""
            cache: false
            sourceSize: Qt.size(384, 384)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: round
            }
        }
        Icon {
            anchors.centerIn: parent
            visible: !face.visible
            sign: "person-picture"
            size: Math.round(person.width * 0.7)
            ink: "#868686"
        }
    }

    // 296x32 px, measured from a capture of Windows 11
    component Box: Rectangle {
        id: box

        property alias input: field
        property string hint: ""
        default property alias buttons: line.data

        Layout.alignment: Qt.AlignHCenter
        visible: !root.busy && !root.errorShown
        color: field.activeFocus ? root.fieldUsed : root.fieldIdle
        implicitWidth: Math.min(296, group.width)
        implicitHeight: 32
        clip: true
        radius: 4
        border {
            width: 1
            color: "#33FFFFFF"
        }

        RowLayout {
            id: line

            anchors {
                fill: parent
                leftMargin: 10
                rightMargin: 4
                topMargin: 2
                bottomMargin: 4
            }
            spacing: 2

            TextInput {
                id: field

                Layout.fillHeight: true
                Layout.fillWidth: true
                activeFocusOnTab: true
                enabled: !root.busy
                clip: true
                maximumLength: 500
                verticalAlignment: TextInput.AlignVCenter
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                renderType: Text.NativeRendering
                color: "#FFFFFF"
                selectionColor: Qt.alpha(root.accent, 0.35)
                selectedTextColor: "#FFFFFF"
                font.family: root.family
                font.pixelSize: root.letters
                Accessible.name: box.hint
                Keys.onPressed: event => {
                    root.guessCaps(event);
                    root.stayAwake();
                }

                Words {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: field.text === ""
                    text: box.hint
                    opacity: 0.72
                }
                HoverHandler {
                    cursorShape: Qt.IBeamCursor
                }
            }
        }
        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: field.activeFocus ? 2 : 1
            color: field.activeFocus ? root.accent : "#8BFFFFFF"
        }
    }

    component BoxButton: Press {
        implicitWidth: 28
        implicitHeight: 24
        signSize: 16
    }

    component Corner: Press {
        id: corner

        property var entries: []
        property var run: null

        font.family: root.family
        font.pixelSize: root.letters
        leftPadding: sign === "" ? 12 : 0
        rightPadding: leftPadding
        onClicked: {
            if (corner.run)
                corner.run();
            else if (flyout.visible)
                flyout.close();
            else
                flyout.open();
        }

        Flyout {
            id: flyout

            entries: corner.entries
            ground: root.menuGround
            accent: root.accent
            pace: root.pace
            font.family: root.family
            font.pixelSize: root.letters
            onAboutToShow: root.menu = flyout
        }
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#0B172A" }
            GradientStop { position: 0.55; color: "#13294B" }
            GradientStop { position: 1.0; color: "#0A1120" }
        }
    }
    Image {
        id: wall

        anchors.fill: parent
        visible: status === Image.Ready
        source: root.shown ? root.picture : ""
        sourceSize: Qt.size(Math.max(1, Math.round(width * Screen.devicePixelRatio)), Math.max(1, Math.round(height * Screen.devicePixelRatio)))
        cache: false
        asynchronous: true
        retainWhileLoading: true
        fillMode: Image.PreserveAspectCrop
    }
    MultiEffect {
        anchors.fill: wall
        source: wall.visible ? wall : null
        visible: source !== null && opacity > 0
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1
        blurMax: 64
        scale: root.passwordView ? 1.08 : 1
        opacity: root.passwordView ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: 200 * (root.pace || 1)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.easeIn
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: 350 * root.pace
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.easeIn
            }
        }
    }
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, !root.passwordView ? 0.12 : root.highContrast ? 1 : 0.35)

        Behavior on color {
            ColorAnimation {
                duration: 200 * (root.pace || 1)
            }
        }
    }

    Item {
        id: passwordArea

        width: root.width
        height: root.height
        y: root.passwordView ? 0 : 48
        visible: root.passwordView
        opacity: root.passwordView ? 1 : 0

        Behavior on y {
            NumberAnimation {
                duration: 333 * root.pace
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.decelerate
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: 180 * (root.pace || 1)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.easeIn
            }
        }

        MouseArea {
            anchors.fill: parent
            onPressed: root.takeFocus()
        }

        ColumnLayout {
            id: group

            // From the top, so the picture stays put when the field gives way to a message
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(16, Math.round(root.height * 0.42) - 152)
            width: Math.min(340, root.width - 48)
            spacing: 15
            scale: root.magnified ? Math.min(1.5, (root.width - 16) / width) : 1

            Behavior on scale {
                NumberAnimation {
                    duration: 167 * root.pace
                }
            }

            Person {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: Math.round(Math.min(192, Math.max(96, root.height * 0.22)))
                picture: root.asksName ? "" : root.avatar
            }
            Words {
                Layout.alignment: Qt.AlignHCenter
                Layout.maximumWidth: root.width - 48
                elide: Text.ElideRight
                text: root.name
                font.pixelSize: 28
                font.weight: Font.DemiBold
            }
            Box {
                id: nameBox

                Layout.topMargin: 10
                visible: root.asksName && !root.busy && !root.errorShown
                hint: root.tr("User name")
                input.onAccepted: passwordBox.input.forceActiveFocus()
            }
            Box {
                id: passwordBox

                Layout.topMargin: root.asksName ? 0 : 10
                hint: root.tr("Password")
                input.echoMode: reveal.pressed ? TextInput.Normal : TextInput.Password
                input.onAccepted: root.submit()

                BoxButton {
                    id: reveal

                    visible: passwordBox.input.text !== ""
                    sign: reveal.pressed ? "eye-off" : "eye"
                    hint: root.tr("Show password")
                }
                BoxButton {
                    enabled: root.emptyAllowed || passwordBox.input.text !== ""
                    sign: "arrow-right"
                    hint: root.tr("Sign in")
                    onClicked: root.submit()
                }
            }
            Words {
                Layout.alignment: Qt.AlignHCenter
                visible: passwordBox.visible && Boolean(root.capsLight ?? root.capsGuess)
                text: root.tr("Caps Lock is on")
            }
            Words {
                Layout.alignment: Qt.AlignHCenter
                visible: passwordBox.visible && text !== ""
                text: root.keyWords
            }
            Shape {
                id: ring

                Layout.topMargin: 6
                Layout.alignment: Qt.AlignHCenter
                visible: root.busy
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
            Words {
                Layout.topMargin: 10
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: root.errorShown && !root.busy
                text: root.error
                Accessible.role: Accessible.AlertMessage
                Accessible.name: text
            }
            Press {
                id: okButton

                Layout.topMargin: 6
                Layout.alignment: Qt.AlignHCenter
                visible: root.errorShown && !root.busy
                implicitWidth: 120
                implicitHeight: 32
                ground: "#33FFFFFF"
                groundHover: "#40FFFFFF"
                groundHeld: "#26FFFFFF"
                font.family: root.family
                font.pixelSize: root.letters
                text: root.tr("OK")
                onClicked: root.typeIn("")
            }
        }

        ListView {
            id: people

            anchors {
                bottom: parent.bottom
                left: parent.left
                bottomMargin: 24
                leftMargin: 24
            }
            width: Math.min(280, root.width * 0.4)
            height: Math.min(contentHeight, root.height * 0.4)
            interactive: contentHeight > height
            model: root.others
            delegate: Press {
                id: other

                required property var modelData
                required property int index

                width: Math.min(implicitWidth, people.width)
                implicitHeight: 64
                leftPadding: 12
                rightPadding: 12
                ground: modelData.chosen ? "#1AFFFFFF" : "transparent"
                hint: modelData.name
                onActiveFocusChanged: {
                    if (activeFocus)
                        people.currentIndex = index;
                }
                onClicked: root.otherChosen(index)

                contentItem: RowLayout {
                    spacing: 12

                    Person {
                        implicitWidth: 48
                        picture: other.modelData.picture ?? ""
                    }
                    Words {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: other.modelData.name
                        font.pixelSize: root.letters + 1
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

            Loader {
                sourceComponent: root.signs
                visible: status === Loader.Ready
            }
            Repeater {
                model: root.buttons

                Corner {
                    required property var modelData

                    visible: text !== "" || sign !== ""
                    sign: modelData.sign ?? ""
                    text: modelData.text()
                    hint: text === "" ? modelData.hint : `${modelData.hint}: ${text}`
                    entries: modelData.entries?.() ?? []
                    run: modelData.run ?? null
                }
            }
            Corner {
                sign: "accessibility"
                hint: root.tr("Accessibility")
                entries: [
                    { sign: "zoom-in", text: root.tr("Magnifier"), checked: root.magnified, run: () => root.magnified = !root.magnified },
                    { sign: "dark-theme", text: root.tr("High contrast"), checked: root.highContrast, run: () => root.highContrast = !root.highContrast }
                ]
            }
            Corner {
                visible: root.power.length > 0
                sign: "power"
                hint: root.tr("Power")
                entries: root.power
            }
        }
    }

    Item {
        id: clockView

        width: root.width
        height: root.height
        y: root.passwordView ? -height : 0
        opacity: root.passwordView || !root.clockShown ? 0 : 1
        visible: opacity > 0

        Behavior on y {
            NumberAnimation {
                duration: 333 * root.pace
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.decelerate
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: 200 * (root.pace || 1)
            }
        }

        Column {
            anchors {
                horizontalCenter: parent.horizontalCenter
                top: parent.top
                topMargin: Math.round(root.height * 0.11)
            }

            Words {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.time
                font.pixelSize: Math.round(Math.min(132, root.width * 0.13))
                font.weight: Font.DemiBold
            }
            Words {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.date
                font.pixelSize: 25
                font.weight: Font.DemiBold
            }
            Words {
                anchors.horizontalCenter: parent.horizontalCenter
                topPadding: 24
                visible: text !== ""
                text: root.keyWords
            }
        }
        Loader {
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 32
            }
            sourceComponent: root.cards
        }
        Loader {
            anchors {
                bottom: parent.bottom
                right: parent.right
                bottomMargin: 24
                rightMargin: 32
            }
            sourceComponent: root.clockSigns
        }
    }

    Item {
        id: clockKeys

        focus: true
    }

    // Under the cards, over the picture; also on a screen that shows no clock
    MouseArea {
        z: -1
        anchors.fill: parent
        onClicked: root.typeIn("")
    }
}
