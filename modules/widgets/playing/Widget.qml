// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property string tone: root.w.settings.tone ?? "white"
    readonly property var media: root.w.services.media
    readonly property bool there: Boolean(root.media?.title)

    Photo {
        id: art

        visible: root.there && source != ""
        width: visible ? parent.height : 0
        height: parent.height
        source: root.media?.artUrl ?? ""
    }

    Column {
        x: art.width > 0 ? art.width + 20 : 0
        width: parent.width - x
        anchors.verticalCenter: parent.verticalCenter

        Ink {
            width: parent.width
            face: "tall"
            px: 64
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 30
            tone: root.tone
            text: (root.there ? root.media.title : root.w.tr("Nothing is playing")).toUpperCase()
        }
        Ink {
            width: parent.width
            face: "tall"
            px: 26
            opacity: 0.8
            tone: root.tone
            text: String(root.media?.artist ?? "").toUpperCase()
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.there
        cursorShape: Qt.PointingHandCursor
        onClicked: root.media.playPause()
    }
}
