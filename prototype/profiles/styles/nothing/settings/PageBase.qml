// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml, component Page (GPL-3.0)
import QtQuick
import qs.pieces
import ".."
import "pages"

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    readonly property bool isSubPage: Boolean(root.control?.isSubPage ?? false)
    readonly property string pageTitle: String((root.isSubPage ? "" : root.kit.table?.pageTitle(root.control?.nState?.currentPageIdx ?? -1)) || root.control?.title || "")

    implicitWidth: line.implicitWidth
    implicitHeight: root.isSubPage ? 44 : line.implicitHeight

    Rectangle {
        id: back

        visible: root.isSubPage
        width: 44
        height: 44
        radius: 22
        color: area.containsMouse ? root.kit.trackBg : root.kit.tile

        SettingsIcon {
            anchors.centerIn: parent
            name: "arrow_back"
            size: 16
            color: root.kit.fg
            accentColor: root.kit.accent
        }
        TapArea {
            id: area

            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                const state = root.control?.nState;
                const above = root.kit.table?.page(state?.currentPageIdx ?? -1)?.parent;
                if (above && state.subPageIdxStack.length === 0)
                    state.currentPageIdx = above;
                else
                    state?.closeSubPage();
            }
        }
    }
    GlyphLabel {
        id: line

        x: root.isSubPage ? 60 : 0
        width: parent.width - x
        anchors.verticalCenter: parent.verticalCenter
        text: root.pageTitle
        elide: Text.ElideRight
        color: root.kit.subfg
    }
}
