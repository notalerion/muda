// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (modules/waffle/screenSnip/WScreenSnip.qml), GPL-3.0.
import QtQuick
import qs.pieces
import "../../../styles/windows"

ScreenPanel {
    id: root

    slot: "screenshot"
    style: "windows"
    everywhere: true

    Skin {
        part: root
    }

    content: WRegionSelectionPanel {
        services: root.services
        screen: root.screen
        onCancelled: root.close()
        onFired: action => {
            const capture = root.services.capture;
            root.closeAndRun(0, () => action(capture));
        }
    }

    CaptureCount {
        screen: root.committed ? root.screen : null
        capture: root.services.capture
        style: root.style

        content: Rectangle {
            implicitWidth: 48
            implicitHeight: 48
            radius: Looks.radius.large
            color: Looks.colors.bg0Base
            border.width: 1
            border.color: Looks.colors.bg2Border

            WText {
                anchors.centerIn: parent
                text: root.services.capture.waiting
                color: Looks.colors.fg
                font.pixelSize: 20
                font.weight: Looks.font.weight.strong
            }
        }
    }
}
