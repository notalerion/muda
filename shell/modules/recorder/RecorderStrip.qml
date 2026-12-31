// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/recorder/nothing/RecorderPill.qml
// 3, 2, 1, a frame around the area and the strip beside it. Nothing is drawn inside the area once it records
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.controls

Item {
    id: root

    required property var recording
    readonly property var capture: root.recording.capture
    readonly property bool counts: root.recording.counts
    readonly property rect area: root.recording.area
    readonly property var place: root.recording.placeOf(pill.width, pill.height)
    readonly property Item strip: pill

    function tr(text: string): string {
        return root.recording.services.i18n.tr(text);
    }

    Rectangle {
        visible: !root.recording.whole
        x: root.area.x - 2
        y: root.area.y - 2
        width: root.area.width + 4
        height: root.area.height + 4
        color: "transparent"
        border.width: 2
        border.color: root.counts ? Colours.palette.primary : Colours.palette.error
    }

    StyledRect {
        visible: root.counts
        x: root.area.x + (root.area.width - width) / 2
        y: root.area.y + (root.area.height - height) / 2
        implicitWidth: 140
        implicitHeight: 140
        radius: Tokens.rounding.full
        color: Colours.palette.primaryContainer

        StyledText {
            anchors.centerIn: parent
            text: String(root.capture.counting)
            color: Colours.palette.onPrimaryContainer
            font.pixelSize: 72
        }
    }

    StyledRect {
        id: pill

        visible: root.place.fits
        x: root.place.x
        y: root.place.y
        implicitWidth: pillRow.implicitWidth + Tokens.padding.medium * 2
        implicitHeight: pillRow.implicitHeight + Tokens.padding.small * 2
        radius: Tokens.rounding.full
        color: Colours.palette.surfaceContainer

        RowLayout {
            id: pillRow

            anchors.centerIn: parent
            spacing: Tokens.spacing.small

            Key {
                icon: "stop"
                description: root.tr("Stop")
                inactiveColour: Colours.palette.error
                inactiveOnColour: Colours.palette.onError
                onClicked: root.capture.stopRecording()
            }
            StyledText {
                visible: !root.counts
                text: root.capture.recordTime
                color: root.capture.paused ? Colours.palette.onSurfaceVariant : Colours.palette.onSurface
                font: Tokens.font.mono.medium
            }
            TextButton {
                visible: root.counts
                text: root.tr("Cancel")
                type: TextButton.Tonal
                onClicked: root.capture.cancelCountdown()
            }
            Key {
                visible: !root.counts && root.capture.canPause
                icon: root.capture.paused ? "play_arrow" : "pause"
                description: root.tr(root.capture.paused ? "Resume" : "Pause")
                onClicked: root.capture.togglePause()
            }
            Key {
                visible: !root.counts && !root.capture.useObs
                icon: root.capture.mic ? "mic" : "mic_off"
                description: root.tr("Microphone")
                onClicked: root.capture.set("mic", !root.capture.mic)
            }
            Key {
                visible: !root.counts && !root.capture.useObs
                icon: "delete"
                description: root.tr("Delete")
                onClicked: root.capture.discardRecording()
            }
        }
    }

    component Key: IconButton {
        type: IconButton.Tonal
        isRound: true
    }
}
