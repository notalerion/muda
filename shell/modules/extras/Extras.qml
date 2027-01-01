// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

// Hot corners, the window with all games, and the question after signing in. Each is there only while
// it is needed
Scope {
    id: root

    readonly property var services: SettingsKit.services
    readonly property var touch: root.services?.touch ?? null
    readonly property var again: root.services?.openAgain ?? null
    readonly property var games: root.services?.games ?? null

    Variants {
        model: [].concat(...Quickshell.screens.map(s => Object.entries(root.touch?.corners ?? {}).filter(c => c[1] !== "none").map(c => ({ screen: s, corner: c[0], action: c[1] }))))

        PanelWindow {
            id: spot

            required property var modelData

            screen: spot.modelData.screen
            anchors {
                top: spot.modelData.corner.startsWith("top")
                bottom: spot.modelData.corner.startsWith("bottom")
                left: spot.modelData.corner.endsWith("left")
                right: spot.modelData.corner.endsWith("right")
            }
            implicitWidth: 2
            implicitHeight: 2
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            // Above the bar, below a full screen: no corner in the middle of a game
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "muda-corner"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            HoverHandler {
                id: over
            }
            Timer {
                interval: root.touch?.wait ?? 300
                running: over.hovered
                onTriggered: root.touch.run(spot.modelData.action)
            }
        }
    }

    FullScreenWays {
        ways: root.services?.fullScreens ?? null
    }

    Variants {
        model: Quickshell.screens.filter(s => s.name === root.services?.allKeys.sign?.screen)

        ShortSign {
            required property ShellScreen modelData

            screen: modelData
            line: root.services.allKeys.sign?.line ?? ""
            more: root.services.allKeys.sign?.more ?? ""
        }
    }

    LazyLoader {
        active: root.again?.asking ?? false

        FloatingWindow {
            title: Tr.tr("Open again")
            color: Look.windowBg
            implicitWidth: 480
            implicitHeight: 220
            minimumSize: Qt.size(480, 220)
            maximumSize: Qt.size(480, 220)
            onVisibleChanged: {
                if (!visible)
                    root.again.answer(false);
            }

            Column {
                x: 28
                y: 24
                width: 424
                spacing: 10

                LookText {
                    width: parent.width
                    text: Tr.tr("Open again what was open?")
                    font.family: Look.titleFont
                    font.pixelSize: 22
                }
                LookText {
                    width: parent.width
                    soft: true
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    text: [...new Set((root.again?.before ?? []).map(w => w.class.split(".").pop()))].join(", ")
                }
            }
            Row {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 24
                spacing: 8

                LookButton {
                    text: Tr.tr("No")
                    onClicked: root.again.answer(false)
                }
                LookButton {
                    text: Tr.tr("Open")
                    primary: true
                    onClicked: root.again.answer(true)
                }
            }
        }
    }

    LazyLoader {
        active: root.games?.open ?? false

        FloatingWindow {
            title: Tr.tr("Games")
            color: Look.windowBg
            implicitWidth: 1100
            implicitHeight: 720
            minimumSize: Qt.size(640, 420)
            onVisibleChanged: {
                if (!visible)
                    root.games.open = false;
            }

            GamesWindow {
                anchors.fill: parent
                games: root.games
            }
        }
    }
}
