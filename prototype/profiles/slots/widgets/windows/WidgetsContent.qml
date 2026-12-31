// SPDX-License-Identifier: GPL-3.0-only
// The panel of Windows 11 around the cards of modules/widgets: slides in from the left, as high as the screen, as wide as its columns
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

Item {
    id: root

    signal closed()

    required property var services
    required property var bus
    property string screenName: ""
    property bool barAtBottom: true
    property real visualMargin: 12
    property bool startOpen: false
    property bool isOpen: false
    property alias openProgress: motion.progress
    property real availableWidth: 1920
    property real availableHeight: 1032
    readonly property int padding: 24
    readonly property var board: loader.item

    function open(): void {
        root.isOpen = true;
        motion.open();
        root.forceActiveFocus();
    }

    function close(): void {
        root.isOpen = false;
        motion.close();
    }

    implicitWidth: pane.implicitWidth + root.visualMargin * 2
    implicitHeight: pane.implicitHeight + root.visualMargin * 2
    focus: true

    Keys.onEscapePressed: event => {
        event.accepted = Boolean(root.board?.adding);
        if (event.accepted)
            root.board.adding = false;
    }

    Component.onCompleted: {
        if (root.startOpen)
            root.open();
    }

    PanelMotion {
        id: motion

        solid: true
        onClosed: root.closed()
    }

    WPane {
        id: pane

        anchors {
            left: parent.left
            top: parent.top
            bottom: parent.bottom
            margins: root.visualMargin
        }
        opacity: motion.fade
        transform: Translate {
            x: -(1 - root.openProgress) * (pane.implicitWidth + root.visualMargin)
        }
        radius: Looks.radius.xLarge
        color: Looks.colors.bgPanelFooterBackground
        borderColor: Looks.colors.bg2Border

        contentItem: Item {
            implicitWidth: (root.board?.implicitWidth ?? 300) + root.padding * 2
            implicitHeight: Math.round(root.availableHeight - root.visualMargin * 2 - 2)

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
                    item.live = Qt.binding(() => root.isOpen);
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
