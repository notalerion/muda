// SPDX-License-Identifier: GPL-3.0-or-later
// From: shell/modules/near/NearWindow.qml
import QtQuick
import Caelestia.I18n

LookButton {
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: 6
    plain: true
    icon: "close"
    Accessible.name: Tr.tr("Close")
}
