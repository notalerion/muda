// SPDX-License-Identifier: GPL-3.0-or-later
// From: AwakeStatus.qml
import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.nexus

Column {
    id: root

    required property color colour
    readonly property var service: SettingsKit.services?.notifications ?? null

    visible: Boolean(root.service?.focusText)
    spacing: 0

    MaterialIcon {
        fontStyle: Tokens.font.icon.medium
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.service?.onBreak ? "self_improvement" : "timer"
        color: root.colour
        fill: 1

        MouseArea {
            anchors.fill: parent
            anchors.margins: -4
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                const state = ShellState.forScreen(root.QsWindow.window?.screen ?? null);
                if (!state)
                    return;
                state.dashboardTab = 0;
                state.dashboard = !state.dashboard;
            }
        }
    }

    StyledText {
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.service?.focusText ?? ""
        color: root.colour
        font: Tokens.font.label.small
    }
}
