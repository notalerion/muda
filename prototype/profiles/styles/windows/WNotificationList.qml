// SPDX-License-Identifier: GPL-3.0-or-later
// From: https://doc.qt.io/qt-6/qml-qtquick-viewtransition.html
pragma ComponentBehavior: Bound

import QtQuick

WListView {
    id: root

    readonly property real shownHeight: root.contentHeight + root.slack
    property real slack: 0
    property real knownHeight: 0
    property bool rowsChanged: false

    onContentHeightChanged: {
        if (root.rowsChanged && root.knownHeight > 0) {
            settle.stop();
            root.slack += root.knownHeight - root.contentHeight;
            settle.start();
        }
        root.rowsChanged = false;
        root.knownHeight = root.contentHeight;
    }

    displaced: Transition {
        Glide {
            properties: "x,y"
        }
    }
    move: root.displaced
    remove: Transition {
        PropertyAction {
            property: "enabled"
            value: false
        }
        PropertyAction {
            property: "z"
            value: -1
        }
        Glide {
            property: "x"
            to: root.width
        }
    }

    Glide {
        id: settle

        target: root
        property: "slack"
        to: 0
    }

    Connections {
        target: root.model

        function onRowsInserted(): void {
            root.rowsChanged = true;
        }

        function onRowsRemoved(): void {
            root.rowsChanged = true;
        }
    }

    component Glide: NumberAnimation {
        duration: Motion.move
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Motion.enter
    }
}
