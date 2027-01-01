// SPDX-License-Identifier: GPL-3.0-or-later
//
// Sign-in in the look of the start menu (os/grub) and of the disk password (os/plymouth/muda): the same pictures at
// the same place, the password field too, so nothing jumps between them. Sizes are those of a 1920 x 1080 screen.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects

Login {
    id: root

    color: "#0b0b0c"
    uiFont: root.cfgStr("fontFamily", "Inter Variable")

    readonly property real unit: Math.min(root.width / 1400, root.height / 1080)
    readonly property color dim: "#b9b9bc"
    property bool choosingSession: false

    function px(size: real): real {
        return Math.round(size * root.unit);
    }

    function toPassword(): void {
        root.choosingSession = false;
        password.forceActiveFocus();
    }

    onLoginRefused: {
        root.wipe(password);
        root.toPassword();
    }
    onAccountChosen: {
        root.choosingSession = false;
        root.wipe(password);
        (root.typingName && root.currentUser === "" ? name : password).forceActiveFocus();
    }

    onFieldNeeded: root.toPassword()

    Component.onCompleted: root.begin()

    component Words: Text {
        color: root.dim
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: root.uiFont
        font.pixelSize: root.px(17)
    }

    // A line as in the start menu
    component Line: Item {
        id: line

        property string label: ""
        property string note: ""
        property string icon: ""
        property bool chosen: line.activeFocus
        signal used

        width: parent?.width ?? 0
        height: root.px(48)
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: line.label
        Accessible.onPressAction: line.used()
        Keys.onReturnPressed: line.used()
        Keys.onEnterPressed: line.used()
        Keys.onSpacePressed: line.used()
        Keys.onEscapePressed: root.toPassword()

        Rectangle {
            anchors.fill: parent
            radius: root.px(10)
            opacity: line.chosen ? 1 : hover.containsMouse ? 0.5 : 0
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.28) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.1) }
            }
        }
        Image {
            id: sign

            visible: line.icon !== ""
            x: root.px(12)
            anchors.verticalCenter: parent.verticalCenter
            width: root.px(28)
            height: width
            source: line.icon ? Qt.resolvedUrl(line.icon) : ""
            smooth: true
            mipmap: true
        }
        Words {
            anchors {
                left: sign.right
                leftMargin: root.px(14)
                right: more.left
                rightMargin: root.px(8)
                verticalCenter: parent.verticalCenter
            }
            text: line.label
            color: line.chosen ? "#ffffff" : root.dim
            font.pixelSize: root.px(19)
        }
        Words {
            id: more

            anchors {
                right: parent.right
                rightMargin: root.px(14)
                verticalCenter: parent.verticalCenter
            }
            width: Math.min(implicitWidth, root.px(200))
            text: line.note
        }
        MouseArea {
            id: hover

            anchors.fill: parent
            hoverEnabled: true
            onClicked: line.used()
        }
    }

    // The picture that the person chose in Settings, else the first letter of the name
    component Face: Rectangle {
        id: face

        property string account: ""
        property string shownName: ""
        property url other: ""

        radius: width / 2
        color: Qt.rgba(1, 1, 1, 0.1)
        border.color: Qt.rgba(1, 1, 1, 0.35)

        Words {
            anchors.centerIn: parent
            text: face.shownName.trim().slice(0, 1).toUpperCase()
            color: "#ffffff"
            font.pixelSize: Math.round(face.height * 0.42)
        }
        Rectangle {
            id: round

            anchors.fill: parent
            radius: width / 2
            visible: false
            layer.enabled: true
        }
        Image {
            anchors.fill: parent
            source: face.other.toString() !== "" ? face.other : root.pictureOf(face.account)
            sourceSize: Qt.size(256, 256)
            visible: status === Image.Ready
            fillMode: Image.PreserveAspectCrop
            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: round
            }
        }
    }

    Image {
        anchors.fill: parent
        source: Qt.resolvedUrl("sky.png")
        fillMode: Image.PreserveAspectCrop
    }
    Image {
        anchors.centerIn: parent
        // The picture has room for its shadow, so its middle is 20 lower than that of the screen
        anchors.verticalCenterOffset: root.px(20)
        width: root.px(1440)
        height: root.px(1000)
        source: Qt.resolvedUrl("window.png")
        mipmap: true
    }
    MouseArea {
        anchors.fill: parent
        onClicked: root.toPassword()
    }

    // x = 0 is the left edge of the password field
    Item {
        id: side

        x: root.width / 2 - root.px(550)
        y: root.height / 2 - root.px(540)
        width: root.px(460)
        height: root.px(1080)

        Words {
            y: root.px(188)
            text: root.timeText
            color: "#ffffff"
            font.pixelSize: root.px(20)
        }
        Words {
            anchors.right: parent.right
            y: root.px(191)
            text: root.dateText
        }

        // One account
        Face {
            visible: root.users.count < 2 && !root.typingName
            y: root.px(268)
            width: root.px(112)
            height: width
            account: root.currentUser
            shownName: root.resolvedDisplayName
            other: root.avatarOverride
        }
        Words {
            visible: root.users.count < 2 && !root.typingName
            y: root.px(406)
            width: parent.width
            text: root.resolvedDisplayName
            color: "#ffffff"
            font.pixelSize: root.px(26)
        }

        // Several: the chosen one in silver
        ListView {
            id: list

            visible: root.users.count > 1 && !root.typingName
            y: Math.max(root.px(228), root.px(456) - contentHeight)
            width: parent.width
            height: Math.min(contentHeight, root.px(228))
            clip: true
            interactive: contentHeight > height
            model: root.userModelRef
            currentIndex: root.userIdx
            highlightMoveDuration: 0
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

            delegate: Line {
                id: person

                required property int index
                required property string name
                required property string realName

                width: list.width
                height: root.px(57)
                activeFocusOnTab: false
                chosen: person.name === root.currentUser
                Accessible.name: person.realName || person.name
                onUsed: root.choose(person.index)

                Face {
                    x: root.px(10)
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.px(42)
                    height: width
                    account: person.name
                    shownName: person.realName || person.name
                }
                Words {
                    x: root.px(68)
                    width: parent.width - root.px(80)
                    anchors.verticalCenter: parent.verticalCenter
                    text: person.realName || person.name
                    color: person.chosen ? "#ffffff" : root.dim
                    font.pixelSize: root.px(19)
                }
            }
        }

        BorderImage {
            visible: root.typingName
            y: root.px(404)
            width: parent.width
            height: root.px(52)
            source: Qt.resolvedUrl("field.png")

            TextInput {
                id: name

                anchors.fill: parent
                anchors.leftMargin: root.px(18)
                anchors.rightMargin: root.px(18)
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                color: "#ffffff"
                font.family: root.uiFont
                font.pixelSize: root.px(19)
                activeFocusOnTab: root.typingName
                maximumLength: 256
                text: root.typingName ? root.currentUser : ""
                Accessible.name: root.tr("User name")
                onTextEdited: root.currentUser = text.trim()
                onAccepted: root.toPassword()
            }
            Words {
                x: root.px(18)
                anchors.verticalCenter: parent.verticalCenter
                visible: name.text === ""
                text: root.tr("User name")
            }
        }

        // The place of the disk password
        Image {
            y: root.px(470)
            width: parent.width
            height: root.px(52)
            source: Qt.resolvedUrl("field.png")
            mipmap: true

            TextInput {
                id: password

                anchors.fill: parent
                anchors.leftMargin: root.px(18)
                anchors.rightMargin: root.px(18)
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                color: "#ffffff"
                echoMode: TextInput.Password
                passwordCharacter: "\u25cf"
                font.family: root.uiFont
                font.pixelSize: root.px(17)
                font.letterSpacing: root.px(3)
                activeFocusOnTab: true
                readOnly: root.working
                maximumLength: 500
                Accessible.name: root.tr("Password")
                onTextEdited: root.errorText = ""
                onAccepted: root.signIn(text)
                Keys.onUpPressed: root.stepUser(-1)
                Keys.onDownPressed: root.stepUser(1)
                Keys.onEscapePressed: root.wipe(password)
            }
            Words {
                x: root.px(18)
                anchors.verticalCenter: parent.verticalCenter
                visible: password.text === ""
                text: root.tr("Password")
            }
        }

        // The keyboard, as in the disk password; a click changes it if there are several
        Words {
            id: layout

            y: root.px(538)
            width: Math.min(implicitWidth, parent.width)
            visible: root.keyboardLayout !== null
            text: `${root.tr("Keyboard")}: ${root.kbLongName}`
            font.pixelSize: root.px(15)
            font.underline: layout.activeFocus
            activeFocusOnTab: root.severalKeyboards
            Keys.onReturnPressed: root.cycleKeyboardLayout()
            Keys.onSpacePressed: root.cycleKeyboardLayout()
            Accessible.role: root.severalKeyboards ? Accessible.Button : Accessible.StaticText
            Accessible.name: layout.text

            MouseArea {
                anchors.fill: parent
                enabled: root.severalKeyboards
                onClicked: root.cycleKeyboardLayout()
            }
        }
        Words {
            y: root.px(572)
            width: parent.width
            wrapMode: Text.Wrap
            maximumLineCount: 2
            text: root.errorText || (root.working ? root.tr("Signing in...") : "")
            color: "#ffffff"
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }
        Words {
            y: root.px(620)
            visible: Boolean(root.keyboardRef?.capsLock)
            text: root.tr("Caps Lock is on")
            color: "#ffffff"
        }

        Column {
            y: root.px(860) - height
            width: parent.width
            spacing: root.px(6)
            visible: !root.choosingSession

            Line {
                // Accounts that the list does not have
                visible: root.hidesAccounts
                icon: "muda.png"
                label: root.tr("Someone else")
                onUsed: root.askName()
            }
            Line {
                visible: root.sessions.count > 0
                icon: "muda.png"
                label: root.tr("Session")
                note: root.currentSessionName
                onUsed: {
                    root.choosingSession = true;
                    sessions.currentIndex = root.sessionIdx;
                    sessions.forceActiveFocus();
                }
            }
            Repeater {
                model: root.powers(["restart", "off"])

                Line {
                    id: power

                    required property var modelData

                    icon: power.modelData.id === "off" ? "shutdown.png" : "restart.png"
                    label: power.modelData.text
                    onUsed: power.modelData.run()
                }
            }
        }

        ListView {
            id: sessions

            visible: root.choosingSession
            y: root.px(860) - height
            width: parent.width
            height: Math.min(contentHeight, root.px(210))
            spacing: root.px(6)
            clip: true
            model: root.sessionModelRef
            highlightMoveDuration: 0
            Keys.onReturnPressed: {
                root.sessionIdx = currentIndex;
                root.toPassword();
            }
            Keys.onEscapePressed: root.toPassword()

            delegate: Line {
                id: session

                required property int index
                required property string name // qmllint disable shadow

                width: sessions.width
                activeFocusOnTab: false
                chosen: ListView.isCurrentItem
                label: session.name
                onUsed: {
                    root.sessionIdx = session.index;
                    root.toPassword();
                }
            }
        }
    }
}
