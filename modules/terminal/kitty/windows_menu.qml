// SPDX-License-Identifier: GPL-3.0-or-later
// The menu behind the arrow of the title row, at the pointer. Writes "choice:NAME" and ends
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    property bool dark: true
    property var at: null
    readonly property var entries: [
        { text: qsTr("PowerShell"), key: "Ctrl+Shift+T", id: "tab" },
        { text: qsTr("Split pane"), key: "Alt+Shift+D", id: "split" },
        { text: qsTr("New window"), key: "Ctrl+Shift+N", id: "window" },
        null,
        { text: qsTr("Find"), key: "Ctrl+Shift+F", id: "find" },
        { text: qsTr("Settings"), key: "", id: "settings" }
    ]

    function end(choice: string): void {
        if (choice)
            console.info("choice:" + choice);
        Qt.quit();
    }

    FileView {
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/hypr/${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}/muda-profile.json`
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                root.dark = JSON.parse(text()).look?.mode !== "light";
            } catch (e) {}
        }
    }

    Process {
        running: true
        command: ["sh", "-c", "hyprctl -j cursorpos; echo '|'; hyprctl -j monitors"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = this.text.split("\n|\n");
                try {
                    const p = JSON.parse(parts[0]);
                    const m = JSON.parse(parts[1]).find(o => {
                        const turned = o.transform % 2 === 1;
                        const w = (turned ? o.height : o.width) / o.scale, h = (turned ? o.width : o.height) / o.scale;
                        return p.x >= o.x && p.x < o.x + w && p.y >= o.y && p.y < o.y + h;
                    });
                    root.at = { screen: m.name, x: p.x - m.x, y: p.y - m.y };
                } catch (e) {
                    root.end("tab");
                }
            }
        }
    }

    Loader {
        active: root.at !== null

        sourceComponent: PanelWindow {
            id: panel

            screen: Quickshell.screens.find(s => s.name === root.at.screen) ?? Quickshell.screens[0]
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "muda-terminal-menu"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                focus: true
                onPressed: root.end("")
                Keys.onEscapePressed: root.end("")
            }

            Rectangle {
                x: Math.max(4, Math.min(root.at.x - 12, parent.width - width - 4))
                y: Math.max(4, Math.min(root.at.y + 18, parent.height - height - 4))
                width: 280
                height: list.height + 8
                radius: 8
                color: root.dark ? "#2c2c2c" : "#f9f9f9"
                border.color: root.dark ? "#454545" : "#d0d0d0"

                Column {
                    id: list

                    x: 4
                    y: 4
                    width: parent.width - 8

                    Repeater {
                        model: root.entries

                        Rectangle {
                            id: entry

                            required property var modelData

                            width: list.width
                            height: modelData ? 36 : 7
                            radius: 4
                            color: modelData && mouse.containsMouse ? (root.dark ? "#0fffffff" : "#0a000000") : "transparent"

                            Rectangle {
                                visible: !entry.modelData
                                y: 3
                                width: parent.width
                                height: 1
                                color: root.dark ? "#454545" : "#d0d0d0"
                            }

                            Text {
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.dark ? "#ffffff" : "#1a1a1a"
                                font.family: "Selawik"
                                font.pixelSize: 14
                                text: entry.modelData?.text ?? ""
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.dark ? "#c5c5c5" : "#5f5f5f"
                                font.family: "Selawik"
                                font.pixelSize: 12
                                text: entry.modelData?.key ?? ""
                            }

                            MouseArea {
                                id: mouse

                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    if (entry.modelData)
                                        root.end(entry.modelData.id);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
