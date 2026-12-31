// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls.Basic
import Quickshell.Io
import "../kit" as Kit

ListView {
    id: root

    property var look: null
    property var skin: ({})
    property var shown: ({})
    property url source
    property size room
    readonly property string file: shown.file ?? ""
    property real ratio: 1.414
    readonly property int longerSide: Math.min(4000, Math.round(width * Screen.devicePixelRatio * Math.max(1, ratio)))

    function held(ratio: real): real {
        return Math.max(0.2, Math.min(5, ratio || 1.414));
    }

    signal failed

    clip: true
    spacing: 8
    cacheBuffer: Math.max(0, height)
    boundsBehavior: Flickable.StopAtBounds

    ScrollBar.vertical: Kit.Bar {
        ui: root.look
    }

    delegate: Rectangle {
        id: page

        required property int index
        readonly property string picture: `/tmp/page-${index + 1}`

        width: root.width
        height: Math.max(40, width * (sheet.status === Image.Ready ? root.held(sheet.implicitHeight / sheet.implicitWidth) : root.ratio))
        color: "white"

        Image {
            id: sheet

            anchors.fill: parent
            fillMode: Image.PreserveAspectFit
            cache: false
            asynchronous: true
            onStatusChanged: used.running = status === Image.Ready || status === Image.Error
        }

        Process {
            id: used

            command: ["rm", "-f", `${page.picture}.jpg`]
        }

        Process {
            running: true
            command: ["pdftoppm", "-singlefile", "-jpeg", "-f", String(page.index + 1), "-scale-to", String(root.longerSide), root.file, page.picture]
            onExited: sheet.source = `file://${page.picture}.jpg`
        }
    }

    Process {
        running: true
        command: ["env", "pdfinfo", root.file]
        stdout: StdioCollector {
            onStreamFinished: {
                const pages = Number(text.match(/^Pages:\s+(\d+)/m)?.[1] ?? 0);
                const size = text.match(/^Page size:\s+([\d.]+) x ([\d.]+)/m);
                if (size)
                    root.ratio = root.held(size[2] / size[1]);
                if (pages > 0)
                    root.model = pages;
                else
                    root.failed();
            }
        }
    }
}
