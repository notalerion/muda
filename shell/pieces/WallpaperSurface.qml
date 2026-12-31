// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/wallpaper of default and windows, where each had its own
// The panel in which a wallpaper is chosen, without a look, and `choice`, the open list of services.wallpaper.choice.
// The style draws `content`, which is there only while the panel is.
import QtQuick

PanelSurface {
    id: root

    required property Component content
    property var choice: null

    property int cols: 4

    function small(path: string): string {
        const file = root.services.wallpaper.thumbOf(path);
        return file === "" || /^(file|image):/.test(file) ? file : `file://${file}`;
    }

    function typed(event: var, field: Item): void {
        event.accepted = root.choice.press(event.key, root.cols, field.cursorPosition === 0, field.cursorPosition === field.text.length);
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
