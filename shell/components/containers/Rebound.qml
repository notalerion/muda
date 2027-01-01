import QtQuick
import qs.components

Transition {
    id: root

    required property Flickable view
    property bool doneFakeFlick
    readonly property Timer settled: Timer {
        running: root.doneFakeFlick
        interval: 10
        onTriggered: root.doneFakeFlick = false
    }

    onRunningChanged: {
        if (!root.running && !root.doneFakeFlick) {
            root.doneFakeFlick = true;
            root.view.flick(1, 1);
            root.view.flick(-1, -1);
            Qt.callLater(() => root.view.cancelFlick());
        }
    }

    Anim {
        properties: "x,y"
    }
}
