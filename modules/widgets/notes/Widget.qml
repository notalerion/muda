// SPDX-License-Identifier: GPL-3.0-or-later
// One widget is one note. Papers: those of Microsoft Sticky Notes, by eye; the style nothing has only its own ground
import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property string paper: root.w.look.nothing ? "" : ({ yellow: "#fff2ab", green: "#cbf1c4", pink: "#ffcce5", purple: "#e7cfff", blue: "#cde9ff" })[root.w.settings.paper] ?? ""
    readonly property var ground: root.paper ? [root.paper, root.paper] : null
    readonly property var ink: root.paper ? "#2b2b2b" : root.w.look.fg
    // The first line is the name
    readonly property string kept: root.w.settings.text ?? ""

    Flickable {
        id: area

        anchors.fill: parent
        contentHeight: input.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        TextEdit {
            id: input

            width: area.width
            height: Math.max(implicitHeight, area.height)
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            selectByMouse: true
            readOnly: Boolean(root.w.trial)
            color: root.ink
            selectionColor: root.w.look.accent
            selectedTextColor: root.w.look.accentInk
            font.family: root.w.look.font
            font.pixelSize: 13
            onTextChanged: {
                if (activeFocus)
                    root.w.set("text", text);
            }
            onCursorRectangleChanged: {
                if (cursorRectangle.y < area.contentY)
                    area.contentY = cursorRectangle.y;
                else if (cursorRectangle.y + cursorRectangle.height > area.contentY + area.height)
                    area.contentY = cursorRectangle.y + cursorRectangle.height - area.height;
            }

            // The same note may lie on the board and on the desktop
            Binding on text {
                when: !input.activeFocus
                value: root.kept
                restoreMode: Binding.RestoreNone
            }
        }
    }

    Txt {
        visible: input.text === ""
        color: root.ink
        opacity: 0.6
        text: root.w.tr("Take a note")
    }
}
