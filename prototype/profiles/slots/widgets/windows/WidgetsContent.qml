// SPDX-License-Identifier: GPL-3.0-only
// The panel of Windows 11 around the cards of modules/widgets: slides in from the left, as high as the screen, as wide as its columns
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/windows"

PanelView {
    id: root

    required property var services
    property string screenName: ""
    readonly property real visualMargin: 12
    readonly property real shadowRoom: 8
    property real availableWidth: 1920
    readonly property int padding: 24
    readonly property var board: loader.item

    motion: way
    implicitWidth: pane.implicitWidth + root.visualMargin * 2 + root.shadowRoom

    Keys.onEscapePressed: event => {
        event.accepted = Boolean(root.board?.adding);
        if (event.accepted)
            root.board.adding = false;
    }

    PanelMotion {
        id: way

        solid: true
    }

    WPane {
        id: pane

        anchors {
            left: parent.left
            top: parent.top
            bottom: parent.bottom
            margins: root.visualMargin
        }
        opacity: way.fade
        transform: Translate {
            x: -(1 - way.progress) * (pane.implicitWidth + root.visualMargin)
        }
        radius: Looks.radius.xLarge
        color: Looks.colors.bgPanelFooterBackground
        borderColor: Looks.colors.bg2Border

        contentItem: Item {
            implicitWidth: (root.board?.implicitWidth ?? 300) + root.padding * 2
            implicitHeight: Math.max(0, Math.round(root.height - root.visualMargin * 2 - 2))

            Loader {
                id: loader

                anchors.fill: parent
                anchors.margins: root.padding
                anchors.topMargin: 18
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
                    item.room = Qt.binding(() => height);
                    // Two columns of 300, one on a narrow screen
                    item.most = Qt.binding(() => root.availableWidth >= 700 ? 2 : 1);
                }
            }

            WText {
                anchors.centerIn: parent
                visible: !root.board
                color: Looks.colors.subfg
                text: root.services.i18n.tr("Widgets are not installed")
            }
        }
    }
}
