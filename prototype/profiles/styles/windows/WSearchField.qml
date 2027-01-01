// SPDX-License-Identifier: GPL-3.0-or-later
// From: slots/{emoji,share,shortcuts,wallpaper}/windows, which each had their own
import QtQuick

WTextField {
    leftPadding: 34

    FluentIcon {
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        icon: "search"
        implicitSize: 16
        color: Looks.colors.subfg
    }
}
