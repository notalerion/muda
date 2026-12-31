// SPDX-License-Identifier: GPL-3.0-or-later
// The icons of SignIn.qml in the shell; login/windows/Icon.qml draws them in the sign-in
import QtQuick
import "../../../styles/windows"

FluentIcon {
    id: root

    property string sign: ""
    property int size: 20
    property color ink: "#FFFFFF"

    icon: root.sign
    implicitSize: root.size
    color: root.ink
    genuine: true
}
