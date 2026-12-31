// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/wallpaper of default and windows, where each had its own
// The panel in which a wallpaper is chosen, without a look, and `choice`, the open list of services.wallpaper.choice.
// The style draws `content`, which is there only while the panel is.
import QtQuick

PanelSurface {
    id: root

    required property Component content
    property var choice: null

    function fileUrl(path: string): string {
        if (path === "")
            return "";
        return (path.startsWith("file://") || path.startsWith("image://")) ? path : `file://${path}`;
    }

    slot: "wallpaper"
    overBar: true
    fresh: true

    view: PanelView {
        focus: false
        firstFocus: null
        motion: way

        AtOnce {
            id: way
        }

        Loader {
            anchors.fill: parent
            focus: true
            sourceComponent: root.content
        }
    }

    Component.onCompleted: root.choice = root.services.wallpaper.choice.createObject(root)
    onAliveChanged: {
        if (root.alive)
            root.choice?.begin(root.screenName);
        else
            root.choice?.end();
    }

    Connections {
        target: root.choice

        function onDone(): void {
            root.dismiss();
        }
    }
}
