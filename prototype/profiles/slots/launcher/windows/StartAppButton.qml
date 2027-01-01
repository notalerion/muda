// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/startMenu/startPage/StartAppButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

WButton {
    id: root

    required property var appEntry
    required property StartPins pins
    property bool inRow: false

    readonly property string appId: root.appEntry.id
    readonly property string place: root.pins.services.twice.wordOf(root.appId)
    readonly property bool isNew: root.pins.services.apps.isNew(root.appId)

    signal leave

    Keys.onMenuPressed: root.altAction()

    implicitWidth: 96
    implicitHeight: root.inRow ? 40 : 52 + 2 * Looks.text(16)
    horizontalPadding: root.inRow ? 10 : 4
    verticalPadding: 4

    onAppIdChanged: menu.close()
    onClicked: {
        root.pins.services.apps.launch(root.appId);
        root.leave();
    }
    altAction: () => menu.popup()

    contentItem: GridLayout {
        columns: root.inRow ? 3 : 1
        rowSpacing: root.isNew || root.place !== "" ? 2 : 5
        columnSpacing: 16

        WAppIcon {
            Layout.topMargin: root.inRow ? 0 : 6
            Layout.alignment: root.inRow ? Qt.AlignVCenter : Qt.AlignHCenter
            iconName: root.pins.services.apps.iconFor(root.appId)
            implicitSize: root.inRow ? 24 : 32
            tryCustomIcon: false
        }

        WText {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.rightMargin: 4
            text: root.appEntry.name
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            maximumLineCount: root.inRow || root.isNew || root.place !== "" ? 1 : 2
            lineHeight: Looks.text(16)
            lineHeightMode: Text.FixedHeight
            horizontalAlignment: root.inRow ? Text.AlignLeft : Text.AlignHCenter
            verticalAlignment: root.inRow ? Text.AlignVCenter : Text.AlignTop
        }

        WText {
            visible: root.place !== ""
            Layout.alignment: root.inRow ? Qt.AlignVCenter : Qt.AlignHCenter
            height: 16
            text: root.place
            color: Looks.colors.subfg
        }

        NewMark {
            visible: root.isNew && root.place === ""
            Layout.alignment: root.inRow ? Qt.AlignVCenter : Qt.AlignHCenter
        }
    }

    Loader {
        active: root.shouldShowTooltip && !menu.shown

        sourceComponent: WToolTip {
            text: [root.appEntry.name, root.place].filter(Boolean).join(" · ")
            extraVisibleCondition: root.shouldShowTooltip && !menu.shown
        }
    }

    WMenuLoader {
        id: menu

        rows: () => root.pins.menu(root.appId)
        onLeave: root.leave()
    }
}
