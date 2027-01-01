// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Quick.qml (the delegate of `notes`)
pragma ComponentBehavior: Bound

import QtQuick
import ".."

Rectangle {
    id: root

    required property var note
    property bool popup: false
    readonly property var service: Theme.services?.notifications ?? null
    property bool choosing: false
    readonly property bool critical: Number(root.note?.urgency ?? 1) === 2
    readonly property string app: String(root.note?.appName ?? "")
    readonly property var buttons: Array.from(root.note?.buttons ?? []).slice(0, 3)

    function tr(text: string): string {
        return Theme.services?.i18n?.tr(text) ?? text;
    }

    function away(): void {
        if (root.popup)
            root.service?.dismissPopup(root.note.id);
        else
            root.service?.dismiss(root.note.id);
    }

    height: body.height + 32
    radius: Theme.corner(26)
    color: Theme.tile("quick")
    border { width: root.critical ? 1 : 0; color: Theme.red }

    Tap {
        id: tap

        radius: root.radius
        onTapped: {
            root.service?.invokeAction(root.note.id, "default");
            root.away();
        }
        onMenu: root.away()
        Keys.onDeletePressed: root.away()
    }

    Rectangle {
        x: 18
        y: 16
        width: 42
        height: 42
        radius: 21
        color: Theme.s3

        AppSign {
            anchors.centerIn: parent
            width: 24
            height: 24
            names: [String(root.note?.appIcon ?? ""), root.app]
        }
    }

    Column {
        id: body

        x: 74
        y: 16
        width: parent.width - x - 18

        Lb {
            width: parent.width - (cross.visible ? 24 : 0) - (more.shown ? 26 : 0)
            elide: Text.ElideRight
            text: `${root.app || root.tr("app")} · ${root.note?.timeStr || root.tr("now")}`
            px: 11
        }

        Text {
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            maximumLineCount: 1
            text: String(root.note?.summary || root.app || root.tr("Notification"))
            font { family: Theme.ui; pixelSize: 15; weight: Font.DemiBold }
            color: Theme.fg
        }

        Text {
            width: parent.width
            visible: text !== ""
            topPadding: 2
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: String(root.note?.words ?? "")
            font { family: Theme.ui; pixelSize: 14 }
            color: Theme.grey
        }

        Row {
            visible: root.buttons.length > 0
            topPadding: 10
            spacing: 8

            Repeater {
                model: root.buttons

                Rectangle {
                    id: act

                    required property var modelData

                    width: Math.min(actText.implicitWidth + 28, (body.width - 16) / Math.max(1, root.buttons.length))
                    height: 32
                    radius: Theme.corner(16)
                    color: Theme.s3

                    Lb {
                        id: actText

                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, parent.width - 16)
                        elide: Text.ElideRight
                        text: String(act.modelData.text || act.modelData.identifier)
                        px: 10
                        color: Theme.fg
                    }

                    Tap {
                        onTapped: root.service?.invokeAction(root.note.id, act.modelData.identifier)
                    }
                }
            }
        }

        NoteChoices {
            width: parent.width
            visible: root.choosing
            note: root.note
        }
    }

    Icon {
        id: more

        readonly property bool shown: visible && (root.choosing || tap.containsMouse || moreTap.containsMouse || crossTap.containsMouse || tap.activeFocus || moreTap.activeFocus)

        anchors { right: parent.right; rightMargin: 42; top: parent.top; topMargin: 14 }
        visible: Boolean(root.note)
        opacity: more.shown ? 1 : 0
        text: "\u{F01D8}"
        font.pixelSize: 16
        color: root.choosing ? Theme.fg : Theme.grey

        Tap {
            id: moreTap

            anchors.margins: -4
            onTapped: root.choosing = !root.choosing
        }
    }

    Icon {
        id: cross

        anchors { right: parent.right; rightMargin: 16; top: parent.top; topMargin: 14 }
        visible: tap.containsMouse || crossTap.containsMouse || moreTap.containsMouse || tap.activeFocus
        text: "\u{F0156}"
        font.pixelSize: 16
        color: Theme.grey

        Tap {
            id: crossTap

            anchors.margins: -6
            activeFocusOnTab: false
            onTapped: root.away()
        }
    }
}
