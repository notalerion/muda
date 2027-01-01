// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Components
import qs.components
import qs.modules.nexus
import qs.services

Scope {
    id: root

    readonly property var services: SettingsKit.services
    readonly property var touch: root.services?.touch ?? null
    readonly property var edges: ({ top: Qt.TopEdge, bottom: Qt.BottomEdge, left: Qt.LeftEdge, right: Qt.RightEdge })

    function isInCorner(at: var, screen: var, corner: string): bool {
        const x = corner.includes("left") ? screen.x : screen.x + screen.width - 1;
        const y = corner.includes("top") ? screen.y : screen.y + screen.height - 1;
        return Math.abs(at?.x - x) <= 2 && Math.abs(at?.y - y) <= 2;
    }

    Variants {
        model: [].concat(...Quickshell.screens.map(s => Object.entries(root.touch?.corners ?? {}).filter(c => c[1] !== "none").map(c => ({ screen: s, corner: c[0], action: c[1] }))))

        ExclusionZone {
            id: spot

            required property var modelData
            property bool done: false
            readonly property Timer stay: Timer {
                interval: root.touch?.wait ?? 300
                running: spot.hovered && !spot.done
                onTriggered: {
                    spot.done = true;
                    root.touch.run(spot.modelData.action);
                }
            }
            readonly property Timer leaving: Timer {
                interval: 500
                repeat: true
                running: spot.done && !spot.hovered
                onTriggered: Hypr.extras.batchRequest(["j/cursorpos"], at => {
                    if (!spot.hovered && !root.isInCorner(at, spot.modelData.screen, spot.modelData.corner))
                        spot.done = false;
                })
            }

            screen: spot.modelData.screen.name
            name: "muda-corner"
            edge: Object.keys(root.edges).filter(side => spot.modelData.corner.includes(side)).reduce((all, side) => all | root.edges[side], 0)
            zone: -1
            size: Qt.size(2, 2)
            sensitive: true
        }
    }

    OpenedPart {
        readonly property var ways: root.services?.fullScreens ?? null

        asked: Quickshell.screens.some(s => ways?.on(s.name))
        file: Qt.resolvedUrl("FullScreenWays.qml")
        given: ({ ways })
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
}
