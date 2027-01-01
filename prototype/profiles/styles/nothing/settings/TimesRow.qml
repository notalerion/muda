// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml, page IDLE and component Mark (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import ".."

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    readonly property var events: root.control?.events ?? []

    readonly property int longest: 60
    readonly property int neverAt: 62
    readonly property real pitch: Math.min(15, (width - 60) / root.neverAt)
    readonly property real rowHeight: 76
    readonly property real lineY: root.events.length * root.rowHeight + 18
    readonly property color fg: root.kit.fg
    readonly property color grey: root.kit.subfg
    readonly property color mute: root.kit.quiet
    readonly property color off: root.kit.trackBg
    readonly property var shades: [root.fg, root.grey, root.mute, root.off]

    implicitHeight: root.lineY + 60

    Repeater {
        model: root.longest + 1

        Rectangle {
            required property int index
            readonly property int passed: root.events.filter(e => e.seconds > 0 && e.seconds <= index * 60).length

            x: index * root.pitch
            y: root.lineY - 4
            width: 8
            height: 8
            radius: 4
            color: root.shades[Math.min(passed, root.shades.length - 1)]
        }
    }
    Rectangle {
        x: root.neverAt * root.pitch - 3
        y: root.lineY - 7
        width: 14
        height: 14
        radius: 7
        color: "transparent"
        border.width: 1
        border.color: root.mute
    }
    Repeater {
        model: [0, 15, 30, 45, 60]

        GlyphLabel {
            required property int modelData

            x: Math.max(0, modelData * root.pitch + 4 - width / 2)
            y: root.lineY + 22
            px: 10
            text: String(modelData)
            color: root.grey
        }
    }
    GlyphLabel {
        x: root.neverAt * root.pitch + 14
        y: root.lineY - height / 2
        px: 10
        text: root.kit.tr("Never") ?? "Never"
        color: root.grey
    }

    Repeater {
        model: root.events.length

        Item {
            id: mark

            required property int index
            readonly property var event: root.events[mark.index] ?? ({ key: "", title: "", seconds: 0 })
            readonly property int value: Math.round(mark.event.seconds / 60)
            property int minutes: mark.value

            function put(at: real): void {
                const next = at > root.longest + 0.5 ? 0 : Math.max(1, Math.round(at));
                if (next === mark.minutes)
                    return;
                mark.minutes = next;
                settle.restart();
            }
            function send(): void {
                settle.stop();
                if (mark.minutes !== mark.value)
                    root.control.picked(mark.event.key, mark.minutes * 60);
            }

            x: (mark.minutes === 0 ? root.neverAt : Math.min(mark.minutes, root.longest)) * root.pitch + 4
            y: mark.index * root.rowHeight
            width: 160
            height: root.lineY - y
            activeFocusOnTab: true
            Accessible.role: Accessible.Slider
            Accessible.name: `${mark.event.title}, ${mark.minutes === 0 ? root.kit.tr("Never") : mark.minutes === 1 ? root.kit.tr("1 minute") : root.kit.tr("%1 minutes").arg(mark.minutes)}`
            Keys.onLeftPressed: mark.put(mark.minutes === 0 ? root.longest : Math.min(mark.minutes, root.longest + 1) - 1)
            Keys.onRightPressed: mark.put(mark.minutes === 0 ? root.longest + 1 : mark.minutes + 1)
            onValueChanged: {
                if (!drag.pressed && !settle.running)
                    mark.minutes = mark.value;
            }

            Component.onDestruction: {
                if (settle.running)
                    mark.send();
            }

            Behavior on x {
                NumberAnimation {
                    duration: Motion.off ? 0 : 120
                }
            }

            Timer {
                id: settle

                interval: 400
                onTriggered: {
                    if (!drag.pressed)
                        mark.send();
                }
            }
            Rectangle {
                width: 1
                height: parent.height
                color: mark.activeFocus || drag.pressed || drag.containsMouse ? root.fg : root.mute
            }
            Column {
                readonly property bool turned: mark.x + 12 + width > root.width

                x: turned ? -width - 12 : 12

                GlyphNum {
                    x: parent.turned ? parent.width - width : 0
                    text: mark.minutes === 0 ? "—" : String(mark.minutes)
                    color: root.fg
                }
                GlyphLabel {
                    x: parent.turned ? parent.width - width : 0
                    topPadding: 6
                    px: 10
                    text: mark.event.title
                    color: mark.activeFocus ? root.fg : root.grey
                }
            }
            MouseArea {
                id: drag

                x: parent.x + width > root.width ? -width + 12 : -12
                width: parent.width + 12
                height: root.rowHeight
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.SizeHorCursor
                onPressed: mark.forceActiveFocus()
                onPositionChanged: mouse => {
                    if (drag.pressed)
                        mark.put((drag.mapToItem(root, mouse.x, 0).x - 4) / root.pitch);
                }
                onReleased: mark.send()
            }
        }
    }
}
