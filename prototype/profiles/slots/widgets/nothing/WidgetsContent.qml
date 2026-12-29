// SPDX-License-Identifier: GPL-3.0-or-later
// The black panel of the style nothing around the cards of modules/widgets: as large as its columns
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing"

Item {
    id: root

    required property var services
    required property GlyphTheme theme
    required property var bus
    property string screenName: ""
    property bool startOpen: false
    property bool isOpen: false
    property real availableWidth: 1896
    property real availableHeight: 1000
    property alias openProgress: motion.progress
    readonly property int padding: 20
    readonly property var board: loader.item

    signal closeRequested()
    signal closed()

    function open(): void {
        root.isOpen = true;
        Motion.services = root.services;
        motion.open();
    }

    function close(): void {
        root.isOpen = false;
        motion.close();
    }

    implicitWidth: (root.board?.implicitWidth ?? 300) + root.padding * 2
    implicitHeight: Math.min(root.availableHeight, Math.max(560, (root.board?.implicitHeight ?? 0) + root.padding * 2))

    Component.onCompleted: {
        if (root.startOpen)
            root.open();
    }

    PanelMotion {
        id: motion

        onClosed: root.closed()
    }

    Rectangle {
        anchors.fill: parent
        transform: Translate {
            x: Math.round((1 - root.openProgress) * -28)
        }
        opacity: motion.fade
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
                item.live = Qt.binding(() => root.isOpen);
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
