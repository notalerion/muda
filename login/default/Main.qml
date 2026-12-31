// SPDX-License-Identifier: GPL-3.0-or-later
//
// From: shell/modules/lock/Center.qml (Caelestia): clock in two colours, date, picture in the clam shell, password pill.
// Its colours are those of prototype/profiles/profiles/default.json. The greeter has no plugin of the shell.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects

Login {
    id: root

    color: "#101417"
    uiFont: root.cfgStr("fontFamily", Qt.fontFamilies().includes("Google Sans Flex") ? "Google Sans Flex" : "Inter Variable")

    readonly property bool symbols: Qt.fontFamilies().includes("Material Symbols Rounded")
    readonly property real unit: Math.min(root.width / 1000, root.height / 1080)
    readonly property color ink: "#e0e3e8"
    readonly property color dim: "#c1c7ce"
    readonly property color accent: "#96cdf8"
    property bool typingName: false

    function px(size: real): real {
        return Math.round(size * root.unit);
    }

    function choose(index: int, name: string): void {
        if (name !== root.currentUser)
            password.text = root.errorText = "";
        root.typingName = false;
        root.userIdx = index;
        root.currentUser = name;
        password.forceActiveFocus();
    }

    function stepUser(step: int): void {
        const next = root.userIdx + step;
        if (!root.typingName && next >= 0 && next < root.users.count)
            root.choose(next, root.userNameAt(next));
    }

    function typeName(): void {
        root.typingName = true;
        root.currentUser = password.text = root.errorText = "";
        name.forceActiveFocus();
    }

    onLoginRefused: {
        password.text = "";
        password.forceActiveFocus();
    }

    Component.onCompleted: {
        root.chooseFirstUser();
        for (let i = 0; i < root.users.count; i++) {
            if (root.userNameAt(i) === root.currentUser)
                root.userIdx = i;
        }
        root.typingName = root.users.count === 0;
        (root.typingName && root.currentUser === "" ? name : password).forceActiveFocus();
    }

    component Words: Text {
        color: root.dim
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: root.uiFont
        font.pixelSize: root.px(18)
    }

    component Symbol: Text {
        visible: root.symbols
        color: root.dim
        font.family: "Material Symbols Rounded"
        font.pixelSize: root.px(26)
    }

    component Pill: Rectangle {
        id: pill

        property string label: ""
        property string icon: ""
        property bool chosen: false
        signal used

        implicitWidth: Math.min(row.implicitWidth + root.px(36), root.px(320))
        implicitHeight: root.px(48)
        radius: height / 2
        color: pill.chosen ? root.accent : press.pressed ? "#41484d" : press.containsMouse ? "#31363a" : "#1c2024"
        border.width: pill.activeFocus ? Math.max(2, root.px(2)) : 0
        border.color: root.ink
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: pill.label
        Accessible.onPressAction: pill.used()
        Keys.onReturnPressed: pill.used()
        Keys.onEnterPressed: pill.used()
        Keys.onSpacePressed: pill.used()
        Keys.onEscapePressed: password.forceActiveFocus()

        Row {
            id: row

            anchors.centerIn: parent
            spacing: root.px(8)

            Symbol {
                visible: root.symbols && pill.icon !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: pill.icon
                color: pill.chosen ? "#00344f" : root.dim
                font.pixelSize: root.px(22)
            }
            Words {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, root.px(240))
                text: pill.label
                color: pill.chosen ? "#00344f" : root.ink
                font.pixelSize: root.px(16)
            }
        }
        MouseArea {
            id: press

            anchors.fill: parent
            hoverEnabled: true
            onClicked: pill.used()
        }
    }

    component Field: Rectangle {
        width: root.px(440)
        height: root.px(60)
        radius: height / 2
        color: "#1c2024"
    }

    component Entry: TextInput {
        anchors.fill: parent
        anchors.leftMargin: root.px(60)
        anchors.rightMargin: root.px(60)
        horizontalAlignment: TextInput.AlignHCenter
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: root.ink
        selectionColor: root.accent
        selectedTextColor: "#00344f"
        font.family: root.uiFont
        font.pixelSize: root.px(18)
    }

    Image {
        id: wall

        anchors.fill: parent
        visible: false
        source: root.picture !== "" ? Qt.resolvedUrl(root.picture) : ""
        sourceSize: Qt.size(root.width, root.height)
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
    }
    MultiEffect {
        anchors.fill: parent
        visible: wall.status === Image.Ready
        source: wall
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1
        blurMax: 64
    }
    Rectangle {
        anchors.fill: parent
        visible: wall.status === Image.Ready
        color: Qt.alpha(root.color, 0.6)
    }

    MouseArea {
        anchors.fill: parent
        onClicked: password.forceActiveFocus()
    }

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -root.px(40)
        spacing: root.px(20)

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.px(14)

            Repeater {
                model: root.timeText.split(":")

                Words {
                    required property int index
                    required property string modelData

                    text: modelData
                    color: index === 0 ? root.accent : "#b7c9d9"
                    font.pixelSize: root.px(190)
                    font.weight: Font.DemiBold
                    lineHeight: 0.86
                }
            }
        }
        Words {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.activeLocale.toString(root.now, "dddd • d MMM").toUpperCase()
            color: root.ink
            font.weight: Font.DemiBold
        }

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.px(300)
            height: root.px(210)

            Image {
                id: shell

                anchors.fill: parent
                source: Qt.resolvedUrl("shape.svg")
                sourceSize: Qt.size(width, height)
                layer.enabled: true
            }
            Symbol {
                anchors.centerIn: parent
                visible: root.symbols && !picture.visible
                text: "person"
                font.pixelSize: root.px(110)
            }
            Image {
                id: picture

                anchors.fill: parent
                source: root.avatarOverride !== "" ? root.resolvedAvatar : root.currentUser !== "" && !root.typingName ? `file:///var/lib/AccountsService/icons/${encodeURIComponent(root.currentUser)}` : ""
                sourceSize: Qt.size(512, 512)
                visible: status === Image.Ready
                fillMode: Image.PreserveAspectCrop
                layer.enabled: visible
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: shell
                }
            }
        }

        Words {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.users.count < 2 && !root.typingName
            width: Math.min(implicitWidth, root.px(600))
            text: root.resolvedDisplayName
            color: root.ink
            font.pixelSize: root.px(26)
        }
        ListView {
            id: people

            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.users.count > 1 && !root.typingName
            width: Math.min(contentWidth, root.px(900))
            height: root.px(48)
            orientation: ListView.Horizontal
            spacing: root.px(8)
            clip: true
            model: root.userModelRef
            currentIndex: root.userIdx
            highlightMoveDuration: 0

            delegate: Pill {
                id: person

                required property int index
                required property string name // qmllint disable shadow
                required property string realName

                activeFocusOnTab: false
                chosen: person.name === root.currentUser
                label: person.realName || person.name
                onUsed: root.choose(person.index, person.name)
            }
        }

        Field {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.typingName

            Entry {
                id: name

                activeFocusOnTab: root.typingName
                maximumLength: 256
                text: root.typingName ? root.currentUser : ""
                Accessible.name: root.tr("User name")
                onTextEdited: root.currentUser = text.trim()
                onAccepted: password.forceActiveFocus()
            }
            Words {
                anchors.centerIn: parent
                visible: name.text === ""
                text: root.tr("User name")
            }
        }

        Field {
            anchors.horizontalCenter: parent.horizontalCenter
            border.width: password.activeFocus ? Math.max(1, root.px(2)) : 0
            border.color: "#41484d"

            Symbol {
                x: root.px(20)
                anchors.verticalCenter: parent.verticalCenter
                text: "lock"
            }
            Entry {
                id: password

                echoMode: TextInput.Password
                passwordCharacter: "\u25cf"
                font.letterSpacing: text === "" ? 0 : root.px(3)
                activeFocusOnTab: true
                readOnly: root.busy || root.loggedIn
                maximumLength: 500
                Accessible.name: root.tr("Password")
                onTextEdited: root.errorText = ""
                onAccepted: root.signIn(text)
                Keys.onUpPressed: root.stepUser(-1)
                Keys.onDownPressed: root.stepUser(1)
                Keys.onEscapePressed: text = ""
            }
            Words {
                anchors.centerIn: parent
                visible: password.text === ""
                text: root.busy || root.loggedIn ? root.tr("Signing in...") : root.tr("Password")
            }
            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: root.px(8)
                anchors.verticalCenter: parent.verticalCenter
                width: root.px(44)
                height: width
                radius: width / 2
                color: password.text !== "" ? root.accent : "#262b2f"

                Symbol {
                    anchors.centerIn: parent
                    text: "arrow_forward"
                    color: password.text !== "" ? "#00344f" : root.dim
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: password.text !== ""
                    onClicked: root.signIn(password.text)
                }
            }
        }

        Words {
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.px(600)
            height: root.px(52)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            text: root.errorText || (root.keyboardRef?.capsLock ? root.tr("Caps Lock is on") : "")
            color: root.errorText !== "" ? "#ffb4ab" : root.dim
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }
    }

    Flow {
        id: below

        readonly property real whole: children.reduce((sum, item) => sum + (item.visible ? item.implicitWidth + spacing : 0), -spacing)

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.px(28)
        width: Math.min(below.whole + 1, root.width - root.px(40))
        spacing: root.px(8)

        Pill {
            visible: root.users.count > 0 && root.userModelRef?.containsAllUsers === false
            icon: "person_add"
            label: root.tr("Someone else")
            onUsed: root.typingName ? root.choose(root.userIdx, root.userNameAt(root.userIdx)) : root.typeName()
        }
        Pill {
            readonly property var one: root.keyboardRef?.layouts?.[root.keyboardRef.currentLayout] ?? null

            visible: one !== null
            icon: "keyboard"
            label: one?.longName || root.kbShortName
            onUsed: root.cycleKeyboardLayout()
        }
        Pill {
            visible: root.sessions.count > 0
            icon: "desktop_windows"
            label: root.currentSessionName
            Accessible.name: `${root.tr("Session")}: ${label}`
            onUsed: root.sessionIdx = (root.sessionIdx + 1) % root.sessions.count
        }
        Pill {
            visible: Boolean(root.sddmRef?.canSuspend)
            icon: "bedtime"
            label: root.tr("Sleep")
            onUsed: root.sddmRef.suspend()
        }
        Pill {
            visible: Boolean(root.sddmRef?.canReboot)
            icon: "restart_alt"
            label: root.tr("Restart")
            onUsed: root.sddmRef.reboot()
        }
        Pill {
            visible: Boolean(root.sddmRef?.canPowerOff)
            icon: "power_settings_new"
            label: root.tr("Shut down")
            onUsed: root.sddmRef.powerOff()
        }
    }
}
