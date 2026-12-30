// SPDX-License-Identifier: GPL-3.0-or-later
// The one button of a program: get, open, update; while it works it fills up and a press cancels
import QtQuick
import Quickshell.Widgets
import "parts" as Parts

ClippingRectangle {
    id: root

    property var model: null
    property var look: null
    property string ident: ""
    property bool big: false
    readonly property var what: model.actionOf(ident)
    readonly property bool busy: ["waiting", "working", "removing"].includes(what?.state ?? "")
    readonly property real part: busy ? what.progress ?? -1 : 0
    readonly property bool strong: what?.state === "update" || big && what?.state === "get"
    readonly property color ink: what?.state === "installed" ? look.dim : strong ? look.accentInk : look.tone("onSecondaryContainer", "#d3e5f5", "#0c1d29")

    readonly property bool still: what?.state === "installed" || busy && !what.cancel    // nothing to press now
    readonly property string says: busy && !big ? part >= 0 ? `${Math.round(part * 100)} %` : what.state === "waiting" ? model.tr("Waiting") : what.state === "removing" ? model.tr("Removing") : model.tr("Working") : what?.text ?? ""

    function use(): void {
        if (root.still)
            return;
        if (root.busy)
            root.model.cancel(root.ident);
        else
            root.model.act(root.ident);
    }

    implicitWidth: Math.max(big ? 148 : 84, words.implicitWidth + (busy && !still ? 58 : 36))
    implicitHeight: big ? 48 : 36
    radius: mouse.pressed ? 12 : height / 2
    color: what?.state === "installed" ? "transparent" : Qt.tint(strong ? look.accentColor : look.tone("secondaryContainer", "#384956", "#d3e5f5"), Qt.alpha(ink, mouse.containsMouse && !still ? 0.1 : 0))
    border.width: activeFocus ? 2 : 0
    border.color: strong ? look.text : look.accentColor
    activeFocusOnTab: !still
    Accessible.role: Accessible.Button
    Accessible.name: `${what?.text ?? ""}, ${model.appById[ident]?.name ?? ""}`
    Accessible.onPressAction: use()
    Keys.onReturnPressed: use()
    Keys.onEnterPressed: use()
    Keys.onSpacePressed: use()

    Behavior on radius {
        NumberAnimation {
            duration: 150
            easing.type: Easing.OutCubic
        }
    }

    Behavior on implicitWidth {
        NumberAnimation {
            duration: 200
            easing.type: Easing.OutCubic
        }
    }

    Rectangle {
        visible: root.busy
        width: root.part >= 0 ? root.width * root.part : root.width
        height: root.height
        color: Qt.alpha(root.look.accentColor, root.part >= 0 ? 0.45 : 0.2)
    }

    Parts.Words {
        id: words

        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.busy && !root.still ? -10 : 0
        look: root.look
        strong: true
        color: root.ink
        font.pixelSize: root.big ? 16 : 14
        text: root.says
    }

    Parts.Symbol {
        visible: root.busy && !root.still
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        size: 18
        color: root.ink
        text: "close"
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.still ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: root.use()
    }
}
