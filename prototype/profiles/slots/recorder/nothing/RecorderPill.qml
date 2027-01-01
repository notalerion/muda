// SPDX-License-Identifier: GPL-3.0-or-later
// From: Surface.qml beside it, where it was the window over the area
// 3, 2, 1 in dots, a frame around the area and the pill beside it. Nothing is drawn inside the area once it records
import QtQuick
import QtQuick.Layouts
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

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
        visible: root.counts
        x: root.area.x + (root.area.width - width) / 2
        y: root.area.y + (root.area.height - height) / 2
        width: 140
        height: 140
        radius: 70
        color: Theme.bg

        GlyphNum {
            anchors.centerIn: parent
            text: String(root.capture.counting)
            px: 90
            color: Theme.fg
        }
    }

    Rectangle {
        id: pill

        visible: root.place.fits
        x: root.place.x
        y: root.place.y
        width: pillRow.implicitWidth + 32
        height: 44
        radius: 22
        color: Theme.bg
        border.width: 1
        border.color: Theme.s3

        RowLayout {
            id: pillRow

            anchors.centerIn: parent
            spacing: 16

            Rectangle {
                implicitWidth: 12
                implicitHeight: 12
                radius: stopArea.containsMouse ? 2 : 6
                color: Theme.red

                MouseArea {
                    id: stopArea

                    anchors.fill: parent
                    anchors.margins: -12
                    hoverEnabled: true
                    onClicked: root.capture.stopRecording()
                }
            }
            GlyphLabel {
                text: root.counts ? root.tr("Cancel") : root.capture.recordTime
                color: root.capture.paused ? Theme.grey : Theme.fg
                px: 13

                MouseArea {
                    anchors.fill: parent
                    enabled: root.counts
                    onClicked: root.capture.cancelCountdown()
                }
            }
            PauseMark {
                paused: root.capture.paused
                ink: Theme.fg
                visible: !root.counts && root.capture.canPause

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -10
                    onClicked: root.capture.togglePause()
                }
            }
            DotIcon {
                visible: !root.counts && !root.capture.useObs
                name: root.capture.mic ? "mic" : "mic_off"
                size: 18
                color: root.capture.mic ? Theme.fg : Theme.grey

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -8
                    onClicked: root.capture.set("mic", !root.capture.mic)
                }
            }
            DotIcon {
                visible: !root.counts && !root.capture.useObs
                name: "delete"
                size: 18
                color: Theme.grey

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -8
                    onClicked: root.capture.discardRecording()
                }
            }
        }
    }
}
