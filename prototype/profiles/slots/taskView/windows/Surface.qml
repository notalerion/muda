// Adapted from end-4/dots-hyprland (modules/waffle/taskView/WaffleTaskView.qml), GPL-3.0.
import QtQuick
import "../../../styles/windows"

WPanel {
    id: root

    slot: "taskView"
    covers: true

    view: TaskViewContent {
        services: root.services
        screenName: root.screenName
        panelVisible: root.alive
        screenWidth: root.screen?.width ?? root.width
        screenHeight: root.screen?.height ?? root.height
    }
}
