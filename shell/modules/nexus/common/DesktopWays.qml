// SPDX-License-Identifier: GPL-3.0-or-later
// From: TimesRow.qml beside it. How the screens share the desktops, for a style that draws "DesktopWays"
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property string value

    signal picked(value: string)

    Layout.fillWidth: true
    implicitHeight: kitLoader.implicitHeight

    KitLoader {
        id: kitLoader

        row: root
        name: "DesktopWays"
    }
}
