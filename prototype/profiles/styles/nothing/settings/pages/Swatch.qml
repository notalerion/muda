// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Swatch.qml (GPL-3.0)
import QtQuick
import "../.."

Column {
    id: root

    property var kit: null
    property string name: ""
    property color fill: "#000000"
    property color dot: root.kit.accent
    property bool now: false
    property real size: 56

    signal picked

    width: 96
    spacing: 8
    activeFocusOnTab: true
    Accessible.role: Accessible.RadioButton
    Accessible.name: root.name
    Accessible.checked: root.now
    Keys.onPressed: event => {
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key))
            root.picked();
        else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right)
            root.nextItemInFocusChain(event.key === Qt.Key_Right)?.forceActiveFocus();
        else
            return;
        event.accepted = true;
    }

    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.size + 28
        height: width

        Rectangle {
            anchors.centerIn: parent
            width: root.size + 14
            height: width
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: root.activeFocus ? root.kit.fg : area.containsMouse ? root.kit.quiet : "transparent"
        }
        Rectangle {
            anchors.centerIn: parent
            width: root.size
            height: width
            radius: width / 2
            color: root.fill
            border.width: 1
            border.color: root.kit.trackBg

            Rectangle {
                anchors.centerIn: parent
                width: Math.round(root.size * 0.46)
                height: width
                radius: width / 2
                color: root.dot
            }
            Rectangle {
                visible: root.now
                anchors.centerIn: parent
                width: 10
                height: 10
                radius: 5
                color: root.dot.hslLightness > 0.45 ? "#000000" : "#ffffff"
            }
        }
        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.forceActiveFocus();
                root.picked();
            }
        }
    }
    GlyphLabel {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        px: 10
        text: root.name
        color: root.activeFocus || root.now ? root.kit.fg : root.kit.subfg
    }
}
