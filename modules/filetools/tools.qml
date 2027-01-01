// SPDX-License-Identifier: GPL-3.0-or-later
//@ pragma AppId muda-filetools
// The window of the right click menu. Each tool is a file in tools/, opened by its name
import QtQuick
import QtQuick.Layouts
import Quickshell
import "parts"

FloatingWindow {
    id: root

    readonly property Tool tool: loader.item as Tool

    title: root.tool?.title ?? ""
    color: Qt.alpha(Style.base, 1 - Style.clear)
    surfaceFormat.opaque: false
    implicitWidth: root.tool?.size.width ?? 600
    implicitHeight: root.tool?.size.height ?? 480
    minimumSize: Qt.size(480, Math.min(380, root.tool?.size.height ?? 380))
    onClosed: Qt.quit()

    Loader {
        source: "Fingers.qml"
    }

    Shortcut {
        sequence: "Escape"
        onActivated: Qt.quit()
    }

    Zoomed {
        least: root.minimumSize

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Style.shape.margin
            spacing: Style.borders ? 12 : 16

            // Windows has the title in the frame
            Word {
                visible: !Style.ownTitle
                Layout.fillWidth: true
                text: root.title
                elide: Text.ElideMiddle
                font.family: Style.titleFont
                font.pixelSize: Style.dots ? 34 : 26
                font.weight: Style.dots ? Font.Black : Font.Medium
            }

            Word {
                visible: root.tool?.showsFiles ?? false
                Layout.fillWidth: true
                soft: true
                text: Desk.several ? Desk.tr("%1 files").arg(Desk.files.length) : Desk.first
            }

            Loader {
                id: loader

                Layout.fillWidth: true
                Layout.fillHeight: true
                source: `tools/${Quickshell.env("MUDA_TOOL")}.qml`
            }
        }
    }
}
