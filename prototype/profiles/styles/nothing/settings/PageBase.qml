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
    readonly property var nState: root.control?.nState ?? null
    readonly property int above: root.kit.table?.page(root.nState?.currentPageIdx ?? -1)?.parent ?? 0
    readonly property bool leadsBack: root.isSubPage || root.above > 0
    readonly property string pageTitle: String((root.isSubPage ? "" : root.kit.table?.pageTitle(root.nState?.currentPageIdx ?? -1, root.control?.title ?? "")) || root.control?.title || "")

    implicitWidth: line.implicitWidth
    implicitHeight: root.leadsBack ? 44 : line.implicitHeight

    Rectangle {
        id: back

        visible: root.leadsBack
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
                if (root.above && root.nState.subPageIdxStack.length === 0)
                    root.nState.currentPageIdx = root.above;
                else
                    root.nState?.closeSubPage();
            }
        }
    }
    GlyphLabel {
        id: line

        x: root.leadsBack ? 60 : 0
        width: parent.width - x
        anchors.verticalCenter: parent.verticalCenter
        text: root.pageTitle
        elide: Text.ElideRight
        color: root.kit.subfg
    }
}
