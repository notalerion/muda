import QtQuick
import Quickshell

Item {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false

    onCommittedChanged: {
        if (root.committed)
            password.forceActiveFocus();
    }
    Component.onCompleted: {
        if (root.committed)
            password.forceActiveFocus();
    }

    Rectangle {
        anchors.fill: parent
        color: root.tokens.bg
    }

    Column {
        anchors.centerIn: parent
        spacing: 24

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.services.clock.timeText
            color: root.tokens.fg
            font { family: root.tokens.fontFamily; pixelSize: 96 }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 300
            height: 48
            radius: 24
            color: root.tokens.surface
            border { width: 2; color: password.activeFocus ? root.tokens.accent : root.tokens.border }

            TextInput {
                id: password

                anchors { left: parent.left; right: parent.right; margins: 20; verticalCenter: parent.verticalCenter }
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                readOnly: root.services.session.busy
                color: root.tokens.fg
                font.pixelSize: 18
                clip: true

                onAccepted: {
                    root.services.session.authenticate(password.text);
                    password.clear();
                    password.text = " ";
                    password.text = "";
                }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.services.session.busy ? root.services.i18n.tr("Checking...") : root.services.session.error || root.services.i18n.tr("Enter your password")
            textFormat: Text.PlainText
            color: root.tokens.muted
            font { family: root.tokens.fontFamily; pixelSize: 15 }
        }
    }
}
