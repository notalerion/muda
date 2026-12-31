// SPDX-License-Identifier: GPL-3.0-or-later
// The keyboard layout in use, with more than one: ENG. A click shows them all (Win + Space goes to the next)
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"
import "../menu.js" as Menu

BarButton {
    id: root

    required property var services
    required property var bus
    required property string screenName
    property bool barAtBottom: true
    property string openSlot: ""

    readonly property var board: root.services.layouts

    leftPadding: 6
    rightPadding: 6
    checked: root.openSlot === "layouts"
    onClicked: root.bus.toggle("layouts", root.screenName)
    altAction: () => menu.toggle()

    contentItem: Item {
        implicitWidth: mark.implicitWidth
        implicitHeight: mark.implicitHeight

        WText {
            id: mark

            anchors.centerIn: parent
            text: root.board.active?.mark ?? ""
            color: root.fg
        }
    }

    BarMenu {
        id: menu

        anchorItem: root
        barAtBottom: root.barAtBottom
        model: Menu.items("language", root.services, "", null)
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.shouldShowTooltip && !root.checked && !menu.active
        text: `${root.board.active?.name ?? ""}\n\n${root.services.i18n.tr("To switch input methods, press Win + Space.")}`
    }
}
