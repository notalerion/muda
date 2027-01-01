// SPDX-License-Identifier: GPL-3.0-only
// From: WindowCard.qml and slots/taskView/windows/TaskViewWindow.qml, which each had their own
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import qs.pieces as Pieces

Rectangle {
    id: root

    required property var services
    required property var window
    required property string appId
    required property string title
    property bool shown: true
    property int iconSize: 36
    property int edge: 20
    property real corner: Looks.radius.large
    property size fitted: Qt.size(root.width, root.height)
    readonly property alias hasContent: picture.hasContent

    layer.enabled: root.shown && root.visible && root.width > 0 && root.height > 0 && root.hasContent
    layer.effect: MultiEffect {
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
    }

    Rectangle {
        id: mask

        anchors.fill: parent
        bottomLeftRadius: root.corner
        bottomRightRadius: root.corner
        visible: false
        layer.enabled: root.layer.enabled
    }

    Pieces.WindowPicture {
        id: picture

        anchors.centerIn: parent
        width: root.fitted.width
        height: root.fitted.height
        window: root.window
        shown: root.shown
        live: Boolean(root.services?.wm?.liveWindows)
    }

    Column {
        anchors.centerIn: parent
        visible: !root.hasContent
        spacing: 8

        WAppIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            iconName: root.appId
            services: root.services
            implicitSize: root.iconSize
            tryCustomIcon: false
        }

        WText {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, Math.max(80, root.width - root.edge))
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: root.title
            color: Looks.colors.subfg
        }
    }
}
