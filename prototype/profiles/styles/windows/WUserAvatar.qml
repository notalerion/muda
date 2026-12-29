// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell

Item {
    id: root

    property alias source: img.source
    property alias status: img.status
    property alias sourceSize: img.sourceSize
    property alias fillMode: img.fillMode
    property alias fallbacks: img.fallbacks
    // qmllint disable missing-property
    readonly property bool shown: root.visible && (root.QsWindow.window?.visible ?? true)
    // qmllint enable missing-property

    Layout.alignment: Qt.AlignTop
    implicitWidth: 32
    implicitHeight: 32

    StyledImage {
        id: img

        anchors.fill: parent
        visible: false
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(32, 32)
    }

    Image {
        id: maskCircle

        anchors.fill: parent
        visible: false
        sourceSize: Qt.size(64, 64)
        source: root.shown && img.status === Image.Ready
            ? "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 64 64'%3E%3Ccircle cx='32' cy='32' r='32' fill='black'/%3E%3C/svg%3E"
            : ""
    }

    MultiEffect {
        anchors.fill: parent
        visible: root.shown && img.status === Image.Ready
        source: img
        maskEnabled: true
        maskSource: maskCircle
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
    }
}
