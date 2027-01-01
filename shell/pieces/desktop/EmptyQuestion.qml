// SPDX-License-Identifier: GPL-3.0-or-later
// New: taken out of DesktopIcons.qml
import QtQuick

Question {
    id: root

    required property int count
    property string where: ""

    signal done(yes: bool)

    title: root.count === 1 ? root.tr("Delete File") : root.tr("Delete Multiple Items")
    onDismissed: root.done(false)
    actions: [
        { label: root.tr("Yes"), primary: true, run: () => root.done(true) },
        { label: root.tr("No"), run: () => root.done(false) }
    ]

    Text {
        width: parent.width
        text: [root.count === 1 ? root.tr("Are you sure you want to permanently delete this file?")
            : root.tr("Are you sure you want to permanently delete these %1 items?").arg(root.count), root.where].filter(Boolean).join(" ")
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        font.family: root.skin.font
        font.pixelSize: 14
        color: root.skin.fg
    }
}
