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

    signal leave

    Keys.onMenuPressed: root.altAction()

    implicitWidth: 96
    implicitHeight: root.inRow ? 40 : 84
    horizontalPadding: root.inRow ? 10 : 4
    verticalPadding: 4

    onAppIdChanged: menu.close()
    onClicked: {
        root.pins.services.apps.launch(root.appId);
        root.leave();
    }
    altAction: () => menu.popup()

    contentItem: GridLayout {
        columns: root.inRow ? 2 : 1
        rowSpacing: 5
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
            maximumLineCount: root.inRow ? 1 : 2
            lineHeight: 16
            lineHeightMode: Text.FixedHeight
            horizontalAlignment: root.inRow ? Text.AlignLeft : Text.AlignHCenter
            verticalAlignment: root.inRow ? Text.AlignVCenter : Text.AlignTop
        }
    }

    Loader {
        active: root.shouldShowTooltip && !menu.shown

        sourceComponent: WToolTip {
            text: root.appEntry.name
            extraVisibleCondition: root.shouldShowTooltip && !menu.shown
        }
    }

    WMenuLoader {
        id: menu

        rows: () => root.pins.menu(root.appId)
        onLeave: root.leave()
    }
}
