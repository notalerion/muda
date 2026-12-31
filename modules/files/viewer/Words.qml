// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at modules/twins/notepad (its text can be written), this one only reads
import QtQuick
import QtQuick.Controls.Basic
import Quickshell.Io
import "../kit" as Kit

Flickable {
    id: root

    property var look: null
    property var skin: ({})
    property var shown: ({})
    property url source
    property size room
    readonly property string file: shown.file ?? ""
    readonly property int limit: 262144

    signal failed

    clip: true
    contentWidth: width
    contentHeight: words.implicitHeight + 32
    boundsBehavior: Flickable.StopAtBounds

    ScrollBar.vertical: Kit.Bar {
        ui: root.look
    }

    Text {
        id: words

        x: 20
        y: 16
        width: root.width - 40
        textFormat: Text.PlainText
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        color: root.look.text
        font.family: root.look.monoFont
        font.pixelSize: 13
    }

    Process {
        running: true
        command: ["head", "-c", String(root.limit), "--", root.file]
        stdout: StdioCollector {
            onStreamFinished: {
                const beforeCutLetter = text.slice(0, -4);
                if (/[\u0000\ufffd]/.test(beforeCutLetter))
                    root.failed();
                else
                    words.text = text;
            }
        }
    }
}
