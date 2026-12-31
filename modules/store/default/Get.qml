// SPDX-License-Identifier: GPL-3.0-or-later
// The one button of a program: get, open, update; while it works it fills up and a press cancels
import QtQuick
import Quickshell.Widgets
import ".." as Store
import "parts" as Parts

Store.ProgramButton {
    id: root

    property var model: null
    property var look: null
    readonly property color ink: now.state === "installed" ? look.dim : strong ? look.accentInk : look.tone("onSecondaryContainer", "#d3e5f5", "#0c1d29")
    readonly property bool stops: busy && !still
    readonly property string says: !busy || big ? now.text : part >= 0 ? `${Math.round(part * 100)} %` : now.state === "waiting" ? model.tr("Waiting") : now.state === "removing" ? model.tr("Removing") : model.tr("Working")

    store: model
    implicitWidth: Math.max(big ? 148 : 84, words.implicitWidth + (stops ? 58 : 36))
    implicitHeight: big ? 48 : 36
    radius: pressed ? 12 : height / 2
    color: now.state === "installed" ? "transparent" : Qt.tint(strong ? look.accentColor : look.tone("secondaryContainer", "#384956", "#d3e5f5"), Qt.alpha(ink, hovered && !still ? 0.1 : 0))
    border.width: activeFocus ? 2 : 0
    border.color: strong ? look.text : look.accentColor
    cursorShape: still ? Qt.ArrowCursor : Qt.PointingHandCursor

    Behavior on radius {
        NumberAnimation {
            duration: root.look.time(150)
            easing.type: Easing.OutCubic
        }
    }
    Behavior on implicitWidth {
        NumberAnimation {
            duration: root.look.time(200)
            easing.type: Easing.OutCubic
        }
    }

    ClippingRectangle {
        anchors.fill: parent
        visible: root.busy
        radius: root.radius
        color: "transparent"

        Rectangle {
            width: root.part >= 0 ? root.width * root.part : root.width
            height: root.height
            color: Qt.alpha(root.look.accentColor, root.part >= 0 ? 0.45 : 0.2)
        }
    }

    Parts.Words {
        id: words

        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.stops ? -10 : 0
        look: root.look
        strong: true
        color: root.ink
        font.pixelSize: root.big ? 16 : 14
        text: root.says
    }

    Parts.Symbol {
        visible: root.stops
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        size: 18
        color: root.ink
        text: "close"
    }
}
