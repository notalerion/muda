// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/glyph/Glyph.qml
// Volume, microphone and brightness at the right edge, from below
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.pieces
import "../../../styles/nothing/glyph"

Scope {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-osd-nothing"
    readonly property int reportedExclusiveZone: 0
    readonly property bool visible: Boolean((winLoader.item as PanelWindow)?.visible)
    readonly property bool backingWindowVisible: Boolean((winLoader.item as PanelWindow)?.backingWindowVisible)

    readonly property string sign: shown.kind === "brightness" ? "\u{F00E0}"
        : shown.kind === "mic" ? (shown.muted ? "\u{F036D}" : "\u{F036C}")
        : shown.muted ? "\u{F075F}" : "\u{F057E}"
    readonly property real level: shown.muted ? 0 : shown.value

    ValueShown {
        id: shown

        services: root.services
        bus: root.bus
        screenName: root.screen?.name ?? ""
        committed: root.committed
        time: Math.max(800, Number(root.tokens?.osdTimeout ?? 3000))
    }

    Skin {
        tokens: root.tokens
        services: root.services
    }

    Loader {
        id: winLoader

        active: shown.standing

        // qmllint disable uncreatable-type
        sourceComponent: PanelWindow {
            // qmllint enable uncreatable-type
            id: win

            screen: root.screen
            color: "transparent"
            implicitWidth: Math.ceil(160 * stage.s)
            implicitHeight: Math.ceil(520 * stage.s)

            anchors {
                right: true
            }

            WlrLayershell.namespace: root.surfaceNamespace
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            // Click-through overlay: pointer input passes entirely through OSD
            mask: Region {}

            Stage {
                id: stage

                screen: root.screen

                Lit {
                    x: 150
                    y: 10
                    width: 5
                    height: 500
                    n: 20
                    vertical: true
                    f: Math.min(1, root.level)
                }
                Tag {
                    vertical: true
                    anchors { right: parent.right; rightMargin: 26; verticalCenter: parent.verticalCenter }

                    Icon {
                        text: root.sign
                    }
                    Num {
                        text: Math.round(root.level * 100)
                        font.pixelSize: 30
                    }
                }
            }
        }
    }
}
