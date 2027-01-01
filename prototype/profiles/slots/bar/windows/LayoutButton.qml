// SPDX-License-Identifier: GPL-3.0-or-later
// The keyboard layout in use, with more than one: ENG. A click shows them all (Win + Space goes to the next)
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"
import "../menu.js" as Menu

BarButton {
    id: root

    readonly property var board: root.services.layouts

    leftPadding: 6
    rightPadding: 6
    slot: "layouts"
    rows: Menu.items("language", root.services, "", null)
    tip: `${root.board.active?.name ?? ""}\n\n${root.services.i18n.tr("To switch input methods, press Win + Space.")}`

    contentItem: Item {
        implicitWidth: widest.width
        implicitHeight: mark.implicitHeight

        Column {
            id: widest

            opacity: 0

            Repeater {
                model: root.board.list

                WText {
                    required property var modelData

                    text: modelData.mark
                }
            }
        }

        WText {
            id: mark

            anchors.centerIn: parent
            text: root.board.active?.mark ?? ""
            color: root.fg
        }
    }
}
