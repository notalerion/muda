// SPDX-License-Identifier: GPL-3.0-or-later
// From: the three Log.qml beside it: lines that stay at the end until somebody scrolls up
import QtQuick
import QtQuick.Controls.Basic

ListView {
    id: root

    property var lines: []
    property bool follow: true

    function toEnd(): void {
        if (root.follow)
            root.positionViewAtEnd();
    }

    function lineAt(index: int): var {
        return root.lines[index] ?? { time: 0, level: "info", text: "" };
    }

    function press(key: int): bool {
        const step = ({ [Qt.Key_Up]: -40, [Qt.Key_Down]: 40, [Qt.Key_PageUp]: -height * 0.9, [Qt.Key_PageDown]: height * 0.9, [Qt.Key_Home]: -1e9 })[key];
        if (key === Qt.Key_End)
            root.follow = true;
        else if (step !== undefined) {
            root.contentY = Math.max(root.originY, Math.min(root.originY + root.contentHeight - root.height, root.contentY + step));
            root.follow = step > 0 && root.atYEnd;
        } else
            return false;
        return true;
    }

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    reuseItems: true
    model: ListModel {
        id: rows
    }
    onFollowChanged: toEnd()
    onLinesChanged: {
        const n = root.lines.length;
        if (rows.count > n)
            rows.remove(n, rows.count - n);
        const more = Array.from({ length: n - rows.count }, () => ({}));
        if (more.length)
            rows.append(more);
        Qt.callLater(root.toEnd);
    }
    onMovementEnded: follow = atYEnd
    onHeightChanged: Qt.callLater(root.toEnd)
    onContentHeightChanged: if (follow) Qt.callLater(root.toEnd)
    Keys.onPressed: event => event.accepted = root.press(event.key)

    // Neither the wheel nor the bar counts as a movement
    WheelHandler {
        blocking: false
        target: null
        onWheel: event => {
            if (event.angleDelta.y > 0)
                root.follow = root.contentHeight <= root.height;
            else
                Qt.callLater(() => root.follow = root.atYEnd);
        }
    }

    Connections {
        target: root.ScrollBar.vertical

        function onPressedChanged(): void {
            root.follow = !target.pressed && root.atYEnd;
        }
    }
}
