// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml, component Page (GPL-3.0)
import QtQuick
import ".."
import "pages"

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    readonly property bool isSubPage: Boolean(root.control?.isSubPage ?? false)
    readonly property string pageTitle: String((root.isSubPage ? "" : root.kit?.table?.pageTitle(root.control?.nState?.currentPageIdx ?? -1)) || root.control?.title || "")

    implicitWidth: line.implicitWidth
    implicitHeight: root.isSubPage ? 44 : line.implicitHeight

    Rectangle {
        id: back

        visible: root.isSubPage
        width: 44
        height: 44
        radius: 22
        color: (area.containsMouse ? root.kit?.trackBg : root.kit?.tile) ?? "#1a1a1a"

        SettingsIcon {
            anchors.centerIn: parent
            name: "arrow_back"
            size: 16
            color: root.kit?.fg ?? "#f2f2f2"
            accentColor: root.kit?.accent ?? "#d71921"
        }
        Tap {
            id: area

            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.control?.nState?.closeSubPage()
        }
    }
    GlyphLabel {
        id: line

        x: root.isSubPage ? 60 : 0
        width: parent.width - x
        anchors.verticalCenter: parent.verticalCenter
        text: root.pageTitle
        elide: Text.ElideRight
        color: root.kit?.subfg ?? "#8c8c8c"
    }
}
