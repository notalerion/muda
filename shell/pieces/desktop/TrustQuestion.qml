// SPDX-License-Identifier: GPL-3.0-or-later
// New: taken out of DesktopIcons.qml, now a Question like the others
import QtQuick
import QtQuick.Controls

Question {
    id: root

    required property var shortcut

    signal done

    function close(run: var): void {
        run();
        root.done();
    }

    title: root.tr("Untrusted application shortcut")
    onDismissed: root.done()
    actions: [
        { label: root.tr("Cancel"), run: () => root.done() },
        { label: root.tr("Open as text"), run: () => root.close(() => root.services.files.openAsText(root.shortcut.path)) },
        {
            label: root.tr("Trust and launch"),
            primary: true,
            enabled: Boolean(root.shortcut.path && root.shortcut.execPreview && root.shortcut.sha256),
            run: () => root.close(() => root.services.files.trustAndOpen(root.shortcut.path, root.shortcut.execPreview, root.shortcut.sha256))
        }
    ]

    Column {
        width: parent.width
        spacing: 10

        Line {
            text: root.tr("This shortcut is not marked executable. Review its file name and command before launching.")
            font.pixelSize: 14
            lineHeight: 20
            lineHeightMode: Text.FixedHeight
            color: root.skin.soft
        }

        Rectangle {
            width: parent.width
            height: facts.height + 16
            radius: root.skin.plateRadius
            color: root.skin.foot
            border {
                width: 1
                color: root.skin.cardBorder
            }

            Column {
                id: facts

                x: 8
                y: 8
                width: parent.width - 16
                spacing: 4

                Line {
                    text: root.tr("File: %1").arg(root.shortcut.name)
                    wrapMode: Text.NoWrap
                    elide: Text.ElideMiddle
                    font.weight: Font.DemiBold
                }

                Line {
                    visible: root.shortcut.workDir !== ""
                    text: root.tr("Runs in folder: %1").arg(root.shortcut.workDir)
                    wrapMode: Text.WrapAnywhere
                    font.weight: Font.DemiBold
                }

                Flickable {
                    id: whole

                    width: parent.width
                    height: Math.min(140, Math.max(20, command.implicitHeight))
                    contentWidth: width
                    contentHeight: command.implicitHeight
                    clip: true
                    interactive: contentHeight > height
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {
                        policy: whole.contentHeight > whole.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                    }

                    Line {
                        id: command

                        width: parent.width - 14
                        text: root.tr("Command: %1").arg(root.shortcut.execPreview || root.tr("(none)"))
                        wrapMode: Text.WrapAnywhere
                        color: root.skin.soft
                    }
                }
            }
        }
    }

    component Line: Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        font.family: root.skin.font
        font.pixelSize: 12
        color: root.skin.fg
    }
}
