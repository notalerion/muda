// SPDX-License-Identifier: GPL-3.0-or-later
// From: Frame.qml of this folder, which services, store and task manager had each drawn once more
pragma ComponentBehavior: Bound

import QtQuick

Rectangle {
    id: root

    required property var ui
    required property var win
    property var tr: text => text
    property var captions: ["minimize", "maximize", "close"]
    property int captionHeight: 32
    property var close: () => Qt.quit()
    default property alias content: content.data
    readonly property real captionsWidth: 46 * root.captions.length
    // Hyprland calls every window maximized; the size tells the truth
    readonly property bool filled: root.win?.screen ? root.win.width >= root.win.screen.width - 24 : false

    color: "transparent"

    WindowActs {
        id: acts
    }

    MouseArea {
        anchors.fill: parent
        onDoubleClicked: if (root.captions.includes("maximize")) acts.maximize()

        DragHandler {
            target: null
            dragThreshold: 4
            onActiveChanged: {
                if (active)
                    root.win.startSystemMove();
            }
        }
    }

    Item {
        id: content

        anchors.fill: parent
    }

    Row {
        anchors.right: parent.right

        Repeater {
            model: root.captions

            Rectangle {
                id: caption

                required property string modelData
                readonly property bool closes: modelData === "close"

                function use(): void {
                    if (closes)
                        root.close();
                    else if (modelData === "maximize")
                        acts.maximize();
                    else // Hyprland itself has no minimize; ours keeps the window in the taskbar
                        acts.minimize();
                }

                width: 46
                height: root.captionHeight
                color: mouse.containsMouse ? (closes ? (mouse.pressed ? "#b62d1f" : "#c42b1c") : mouse.pressed ? root.ui.pressed : root.ui.hover) : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: closes ? root.tr("Close") : modelData === "minimize" ? root.tr("Minimize") : root.filled ? root.tr("Restore") : root.tr("Maximize")
                Accessible.onPressAction: use()

                Icon {
                    anchors.centerIn: parent
                    size: 10
                    name: `caption-${caption.modelData === "maximize" && root.filled ? "restore" : caption.modelData}`
                    color: caption.closes && mouse.containsMouse ? "#ffffff" : root.ui.text
                }

                MouseArea {
                    id: mouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: caption.use()
                }
            }
        }
    }
}
