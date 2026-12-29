// SPDX-License-Identifier: GPL-3.0-or-later
// Snipping Tool while it records: 3, 2, 1 in the area, a frame around it, and the strip above it with
// time, pause, stop, microphone, sound and delete. Nothing is drawn inside the area once it records.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../styles/windows"

Item {
    id: root

    required property var services
    required property ShellScreen screen
    readonly property var capture: root.services.capture
    readonly property bool counts: root.capture.counting > 0
    readonly property Item strip: bar

    readonly property bool whole: !root.capture.area
    readonly property rect area: root.whole ? Qt.rect(0, 0, root.width, root.height) : Qt.rect(root.capture.area.x - root.screen.x, root.capture.area.y - root.screen.y, root.capture.area.width, root.capture.area.height)
    readonly property bool above: root.area.y >= bar.height + 16
    readonly property bool below: root.height - root.area.y - root.area.height >= bar.height + 64
    readonly property bool fits: root.whole || root.above || root.below

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    // Everything else is dimmed while it counts
    component Dim: Rectangle {
        visible: root.counts && !root.whole
        color: "#66000000"
    }

    Dim {
        width: root.width
        height: root.area.y
    }
    Dim {
        y: root.area.y + root.area.height
        width: root.width
        height: root.height - y
    }
    Dim {
        y: root.area.y
        width: root.area.x
        height: root.area.height
    }
    Dim {
        x: root.area.x + root.area.width
        y: root.area.y
        width: root.width - x
        height: root.area.height
    }

    Rectangle {
        visible: !root.whole
        x: root.area.x - 2
        y: root.area.y - 2
        width: root.area.width + 4
        height: root.area.height + 4
        color: "transparent"
        border.width: 2
        border.color: root.counts ? "#ffffff" : Looks.colors.danger
    }

    Rectangle {
        id: disc

        visible: root.counts
        x: root.area.x + (root.area.width - width) / 2
        y: root.area.y + (root.area.height - height) / 2
        width: 120
        height: 120
        radius: 60
        color: "#a6000000"

        WText {
            id: number

            anchors.centerIn: parent
            text: root.capture.counting
            color: "#ffffff"
            font.pixelSize: 64
            font.weight: Font.DemiBold
            onTextChanged: beat.restart()
        }

        NumberAnimation {
            id: beat

            target: number
            property: "scale"
            from: 1.35
            to: 1
            duration: 300
            easing.type: Easing.OutCubic
        }
    }

    Item {
        id: bar

        visible: root.fits
        x: Math.round(Math.max(8, Math.min(root.width - width - 8, root.area.x + (root.area.width - width) / 2)))
        y: Math.round(root.whole ? 16 : root.above ? root.area.y - height - 12 : root.area.y + root.area.height + 12)
        width: row.implicitWidth + 16
        height: 48

        WRectangularShadow {
            target: back
        }

        Rectangle {
            id: back

            anchors.fill: parent
            radius: Looks.radius.large
            color: Looks.colors.bg0Base
            border.width: 1
            border.color: Looks.colors.bg2Border
        }

        RowLayout {
            id: row

            anchors.centerIn: parent
            spacing: 4

            StripButton {
                visible: !root.counts
                icon.name: "stop-filled"
                tint: Looks.colors.danger
                tip: root.tr("Stop recording")
                onClicked: root.capture.stopRecording()
            }

            WText {
                Layout.preferredWidth: root.counts ? implicitWidth : Math.max(48, implicitWidth)
                Layout.leftMargin: 6
                Layout.rightMargin: 6
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 14
                font.features: ({ "tnum": 1 })
                text: root.counts ? root.tr("The recording begins") : root.capture.recordTime
                color: root.capture.paused ? Looks.colors.subfg : Looks.colors.fg
            }

            StripButton {
                visible: !root.counts && root.capture.canPause
                icon.name: root.capture.paused ? "play" : "pause"
                tip: root.capture.paused ? root.tr("Resume") : root.tr("Pause")
                onClicked: root.capture.togglePause()
            }

            WToolbarSeparator {
                visible: !root.capture.useObs
            }

            // OBS has its own microphone and sound
            StripButton {
                visible: !root.capture.useObs
                icon.name: root.capture.mic ? "mic-on" : "mic-off"
                tip: root.capture.mic ? root.tr("Mute microphone") : root.tr("Record microphone")
                onClicked: root.capture.set("mic", !root.capture.mic)
            }

            StripButton {
                visible: !root.capture.useObs
                icon.name: root.capture.sound ? "speaker" : "speaker-mute"
                tip: root.capture.sound ? root.tr("Mute system sound") : root.tr("Record system sound")
                onClicked: root.capture.set("sound", !root.capture.sound)
            }

            WToolbarSeparator {
                visible: root.counts || !root.capture.useObs
            }

            StripButton {
                visible: root.counts || !root.capture.useObs
                icon.name: root.counts ? "dismiss" : "delete"
                tip: root.counts ? root.tr("Cancel") : root.tr("Delete this recording")
                onClicked: root.counts ? root.capture.cancelCountdown() : root.capture.discardRecording()
            }
        }
    }

    component StripButton: WToolbarButton {
        id: button

        property color tint: button.fgColor
        property string tip: ""

        implicitWidth: 32
        implicitHeight: 32

        contentItem: Item {
            FluentIcon {
                anchors.centerIn: parent
                icon: button.icon.name
                genuine: true
                implicitSize: 16
                color: button.tint
            }
        }

        WToolTip {
            extraVisibleCondition: button.hovered
            text: button.tip
        }
    }
}
