// SPDX-License-Identifier: GPL-3.0-or-later
// The keyboard layouts, shown for a moment by Win + Space and to choose from by a click on the bar.
// The default style uses it too.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing"

KeyPanel {
    id: root

    readonly property var board: root.services.layouts

    slot: "layouts"
    side: "bottom"
    passive: true
    onOpenChanged: {
        if (root.open)
            root.board.load();
    }

    Timer {
        id: goAway

        running: root.open && !over.hovered
        interval: 1800
        onTriggered: root.dismiss()
    }

    Connections {
        target: root.board

        function onCurrentChanged(): void {
            if (root.open)
                goAway.restart();
        }
    }

    HoverHandler {
        id: over
    }

    card: Row {
        padding: 12
        spacing: 6

        Repeater {
            model: root.board.list

            Rectangle {
                id: choice

                required property var modelData
                required property int index
                readonly property bool lit: root.board.current === choice.index

                width: Math.max(108, name.implicitWidth + 28)
                height: 68
                radius: 18
                color: choice.lit ? (root.tokens?.plain ? root.theme.accent : root.theme.fg) : area.containsMouse ? root.theme.s3 : root.theme.s2

                KeyText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 12
                    tokens: root.tokens
                    text: choice.modelData.mark
                    color: choice.lit ? root.theme.bg : root.theme.fg
                    px: 19
                }

                KeyText {
                    id: name

                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 42
                    tokens: root.tokens
                    text: choice.modelData.name
                    color: choice.lit ? root.theme.bg : root.theme.grey
                    px: 9
                }

                MouseArea {
                    id: area

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        root.board.use(choice.index);
                        root.dismiss();
                    }
                }
            }
        }
    }
}
