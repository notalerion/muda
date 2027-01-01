// SPDX-License-Identifier: GPL-3.0-or-later
// The keyboard layouts, shown for a moment by Win + Space and to choose from by a click on the bar.
// The default style uses it too.
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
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

    GoesAway {
        panel: root
        hovered: root.hovered
        sign: root.board.current
        interval: 1800
    }

    card: Row {
        padding: 12
        spacing: 6

        Repeater {
            model: root.board.list

            KeyChoice {
                id: choice

                required property var modelData
                required property int index

                tokens: root.tokens
                theme: root.theme
                lit: root.board.current === choice.index
                width: Math.max(108, name.implicitWidth + 28)
                height: 68
                onPressed: {
                    root.board.use(choice.index);
                    root.dismiss();
                }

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
            }
        }
    }
}
