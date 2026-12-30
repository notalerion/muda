// SPDX-License-Identifier: GPL-3.0-or-later
// The last step of safe loading (bin/muda, docs/LTS.md): a bar with a way out, made only of what
// Quickshell itself brings, so that nothing of ours can keep it from starting.
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    readonly property string muda: `${Quickshell.env("MUDA_RELEASE")}/bin/muda`
    property string said: "Safe mode: only this bar"
    property string mending: ""

    FileView {
        id: finish

        path: "/run/muda/finish.json"
        watchChanges: true
        printErrors: false
        onFileChanged: finish.reload()
        onLoaded: {
            let now = {};
            try {
                now = JSON.parse(finish.text());
            } catch (e) {
                return;
            }
            root.mending = now.state === "working" ? "Muda is finishing an installation. Please leave the computer on" : now.state === "done" && now.restart ? "The installation is complete. Please restart the computer" : "";
        }
    }

    Process {
        id: rollback

        command: [root.muda, "rollback"]
        stdout: StdioCollector {
            onStreamFinished: if (text.trim() !== "")
                root.said = text.trim().split("\n")[0]
        }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "")
                root.said = text.trim().split("\n")[0]
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bar

            required property var modelData

            screen: bar.modelData
            anchors {
                left: true
                right: true
                bottom: true
            }
            implicitHeight: 48
            color: "#202020"

            Text {
                x: 16
                width: buttons.x - 32
                anchors.verticalCenter: parent.verticalCenter
                text: root.mending || root.said
                color: "white"
                elide: Text.ElideRight
                font.pixelSize: 14
            }

            Row {
                id: buttons

                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Repeater {
                    model: [
                        { text: "Terminal", act: () => Quickshell.execDetached(["sh", "-c", "for t in foot kitty alacritty konsole xterm; do command -v $t >/dev/null && exec $t; done"]) },
                        { text: "Try again", act: () => Quickshell.execDetached([root.muda, "shell", "retry"]) },
                        { text: "Previous version", act: () => rollback.running = true },
                        { text: "Restart", act: () => Quickshell.execDetached(["systemctl", "reboot"]) },
                        { text: "Log out", act: () => Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.exit()"]) }
                    ]

                    Rectangle {
                        id: button

                        required property var modelData

                        width: label.implicitWidth + 24
                        height: 32
                        radius: 4
                        color: area.containsMouse ? "#4a4a4a" : "#353535"

                        Text {
                            id: label

                            anchors.centerIn: parent
                            text: button.modelData.text
                            color: "white"
                            font.pixelSize: 14
                        }

                        MouseArea {
                            id: area

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: button.modelData.act()
                        }
                    }
                }
            }
        }
    }
}
