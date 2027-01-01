// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at LockHost.qml and Pam.qml of the shell, whose lock this replaces, and at hyprlock, which would be one more package
// The lock of the last step of safe loading, made only of what Quickshell brings. Opens on PamResult.Success and on nothing else
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland

Scope {
    id: root

    property string typed: ""
    property string said: ""

    signal emptied

    function ask(password: string): void {
        if (passwd.active)
            return;
        root.typed = password;
        root.said = "";
        if (!passwd.start())
            root.refuse("The password cannot be checked");
    }

    function refuse(why: string): void {
        root.typed = "";
        root.said = root.said || why;
        root.emptied();
    }

    GlobalShortcut {
        appid: "caelestia"
        name: "lock"
        description: "Lock the current session"
        onPressed: lock.locked = true
    }

    Process {
        id: whether

        command: ["hyprctl", "-j", "locked"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    if (JSON.parse(text).locked === true)
                        lock.locked = true;
                } catch (e) {
                    askAgain.start();
                }
            }
        }
    }

    Timer {
        id: askAgain

        interval: 1000
        onTriggered: whether.running = true
    }

    PamContext {
        id: passwd

        config: "passwd"
        configDirectory: Quickshell.shellPath("../assets/pam.d")
        onPamMessage: {
            if (passwd.responseRequired) {
                passwd.respond(root.typed);
                root.typed = "";
            } else if (passwd.message) {
                root.said = passwd.message;
            }
        }
        onCompleted: result => {
            if (result === PamResult.Success) {
                root.typed = "";
                root.said = "";
                root.emptied();
                lock.locked = false;
            } else {
                root.refuse(result === PamResult.Failed ? "Wrong password" : "The password cannot be checked");
            }
        }
    }

    WlSessionLock {
        id: lock

        WlSessionLockSurface {
            id: surface

            color: "#202020"

            Column {
                anchors.centerIn: parent
                width: Math.min(420, surface.width - 40)
                spacing: 16

                Text {
                    width: parent.width
                    text: "Safe mode. Your programs are still open: type your password"
                    color: "white"
                    font.pixelSize: 16
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                }

                Rectangle {
                    width: parent.width
                    height: 40
                    radius: 4
                    color: "#353535"
                    border.width: field.activeFocus ? 2 : 1
                    border.color: field.activeFocus ? "white" : "#6a6a6a"

                    TextInput {
                        id: field

                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        focus: true
                        clip: true
                        echoMode: TextInput.Password
                        readOnly: passwd.active
                        color: "white"
                        font.pixelSize: 16
                        Component.onCompleted: field.forceActiveFocus()
                        onAccepted: root.ask(field.text)

                        Connections {
                            target: root

                            function onEmptied(): void {
                                field.clear();
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    text: passwd.active ? "Checking..." : root.said || " "
                    color: "white"
                    font.pixelSize: 14
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                }

                Text {
                    width: parent.width
                    text: "If it does not open: Ctrl + Alt + F3, sign in there"
                    color: "#a0a0a0"
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
}
