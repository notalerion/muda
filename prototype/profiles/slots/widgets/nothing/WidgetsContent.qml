// SPDX-License-Identifier: GPL-3.0-or-later
// The black panel of the style nothing around the cards of modules/widgets: as large as its columns
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/nothing"

PanelView {
    id: root

    required property var services
    required property GlyphTheme theme
    property string screenName: ""
    property bool barAtBottom: false
    readonly property int away: 12
    readonly property real availableWidth: root.width - root.away * 2
    readonly property real availableHeight: root.height - root.away * 2
    readonly property int padding: 20
    readonly property var board: loader.item

    motion: way

    PanelMotion {
        id: way
    }

    Rectangle {
        x: root.away
        y: root.barAtBottom ? root.height - height - root.away : root.away
        width: (root.board?.implicitWidth ?? 300) + root.padding * 2
        height: Math.min(root.availableHeight, Math.max(560, (root.board?.implicitHeight ?? 0) + root.padding * 2))
        transform: Translate {
            x: Math.round((1 - way.progress) * -28)
        }
        opacity: way.fade
        radius: 28
        color: root.theme.bg
        border.width: 1
        border.color: root.theme.s3

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Loader {
            id: loader

            anchors.fill: parent
            anchors.margins: root.padding
            // The service may be ready after us
            readonly property string board: root.services.widgets?.board ?? ""

            function put(): void {
                if (board !== "" && source.toString() === "")
                    setSource(board, { engine: root.services.widgets.engine });
            }

            onBoardChanged: put()
            Component.onCompleted: put()
            onLoaded: {
                item.live = Qt.binding(() => way.shown);
                item.screen = Qt.binding(() => root.screenName);
                item.room = Qt.binding(() => root.availableHeight - root.padding * 2);
                item.most = Qt.binding(() => root.availableWidth >= 1500 ? 3 : root.availableWidth >= 700 ? 2 : 1);
            }
        }

        GlyphLabel {
            anchors.centerIn: parent
            visible: !root.board
            text: root.services.i18n.tr("Widgets are not installed")
        }
    }
}
