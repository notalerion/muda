// SPDX-License-Identifier: GPL-3.0-or-later
// A font file: its letters, drawn outside the shell (fonts.py look), and "Install" through the service that Settings uses.
// New: looked at pages/fonts/FontPage.qml, which shows only fonts that are installed
pragma ComponentBehavior: Bound

import QtQuick

Question {
    id: root

    required property string path
    property bool listening: true
    readonly property var fonts: root.services.fonts
    readonly property var file: root.fonts.file?.path === root.path ? root.fonts.file : null
    readonly property bool readable: root.file?.ok === true
    readonly property bool installed: root.file?.installed === true
    property bool pressed: false

    signal done()

    function install(): void {
        root.pressed = true;
        root.fonts.install([`file://${root.path.split("/").map(encodeURIComponent).join("/")}`]);
        root.fonts.look(root.path, root.skin.fg);
    }

    dialogWidth: 560
    title: root.file?.title || root.path.split("/").pop()
    onDismissed: root.done()
    Component.onCompleted: root.fonts.look(root.path, root.skin.fg)
    actions: [
        { label: root.tr("Close"), run: () => root.done() },
        {
            label: root.installed ? root.tr("Installed") : root.tr("Install"),
            primary: true,
            enabled: root.listening && root.readable && !root.installed && !root.fonts.busy,
            run: () => root.install()
        }
    ]

    Column {
        width: parent.width
        spacing: 12

        Image {
            visible: status === Image.Ready
            source: root.file?.picture ? `data:image/png;base64,${root.file.picture}` : ""
            width: Math.min(parent.width, implicitWidth / 2)
            height: implicitWidth > 0 ? width * implicitHeight / implicitWidth : 0
        }

        Text {
            visible: text !== ""
            width: parent.width
            text: root.file && !root.readable ? root.tr("This file cannot be read as a font.") : root.pressed ? root.fonts.error || root.fonts.message : ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            font.family: root.skin.font
            font.pixelSize: 14
            color: root.skin.soft
        }
    }
}
