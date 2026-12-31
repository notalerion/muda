import QtQuick
import Quickshell
import Quickshell.Io
// As a file, which Quickshell leaves to Qt: from its own folder it does not find the parts outside it
import "file:///usr/lib/muda/current/os/installer/ui"

// After the sign-in: the password of a disk that is locked alone. /run/muda-data.sock is made by muda-install for it
ShellRoot {
    id: root

    property bool welcomeEnded: Quickshell.env("MUDA_AFTER_WELCOME") !== "1"

    FileView {
        path: root.welcomeEnded ? "" : `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/muda/first-start.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.welcomeEnded = JSON.parse(text()).wanted !== true;
            } catch (e) {
                root.welcomeEnded = true;
            }
        }
        onLoadFailed: root.welcomeEnded = true
    }

    LazyLoader {
        active: root.welcomeEnded

        FloatingWindow {
            id: window

            // "", "asking", or what open-disks answered
            property string state

            function send(): void {
                if (!secret.value || window.state === "asking")
                    return;
                window.state = "asking";
                door.connected = true;
            }

            title: "Open your disk"
            implicitWidth: 460
            implicitHeight: box.implicitHeight + 64
            minimumSize: Qt.size(460, implicitHeight)
            maximumSize: minimumSize
            color: "#1c1c1d"
            onVisibleChanged: if (!visible) Qt.quit()
            Component.onCompleted: {
                const lang = (Quickshell.env("LANG") ?? "").slice(0, 2);
                T.lang = ["es", "pt", "de"].includes(lang) ? lang : "en";
                secret.input.forceActiveFocus();
            }

            Socket {
                id: door

                path: "/run/muda-data.sock"
                onConnectedChanged: {
                    if (connected) {
                        write(secret.value + "\n");
                        flush();
                    } else if (window.state === "asking")
                        window.state = "failed";
                }
                onError: window.state = "failed"
                parser: SplitParser {
                    onRead: line => {
                        window.state = line;
                        door.connected = false;
                        if (line === "open")
                            Qt.quit();
                        secret.value = "";
                        secret.input.forceActiveFocus();
                    }
                }
            }
            Column {
                id: box

                x: 32
                y: 32
                width: parent.width - 64
                spacing: 16
                Keys.onReturnPressed: window.send()
                Keys.onEnterPressed: window.send()
                Keys.onEscapePressed: Qt.quit()

                Words {
                    text: T.tr("Open your second disk")
                    font.pixelSize: 22
                    font.weight: 600
                }
                Words {
                    width: parent.width
                    text: T.tr("Your projects and what else is on it are locked. You find this again in Start: Open my disk.")
                    color: "#a5a5aa"
                }
                Field {
                    id: secret

                    label: T.tr("Password for the disk")
                    secret: true
                    onTyped: if (window.state !== "asking") window.state = ""
                }
                Words {
                    visible: text !== ""
                    width: parent.width
                    text: T.tr(({ asking: "Opening…", wrong: "Wrong password. Type it again", missing: "The disk is not there", failed: "It did not open. Try again" })[window.state] ?? "")
                    color: "#c4c4c8"
                    font.pixelSize: 14
                }
                Row {
                    anchors.right: parent.right
                    spacing: 8

                    Small {
                        text: T.tr("Later")
                        onClicked: Qt.quit()
                    }
                    Small {
                        text: T.tr("Open")
                        strong: true
                        onClicked: window.send()
                    }
                }
            }
        }
    }
}
