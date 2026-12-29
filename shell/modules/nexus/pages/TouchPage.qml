// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Caelestia.I18n
import qs.modules.extras
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Swipes & hot corners")

    TouchBody {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
    }
}
