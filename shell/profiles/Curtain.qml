// SPDX-License-Identifier: GPL-3.0-or-later
// Over a change of style: one still picture of each screen. The new style is built behind it, then the picture melts away.
// New: looked at the still pictures of shell/modules/lock/Lock.qml, ColorPick.qml and end4's region selection
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    required property bool finished // the new style stands behind it
    required property bool locked
    property real motion: 1 // 0: a plain cut

    property bool up: false
    property bool leaving: false
    property real veil: 1
    property int covered: 0
    property var change: null // waits until the pictures are there

    property int beats: 0

    function raise(change: var): void {
        const waiting = root.change !== null;
        root.change = change;
        if (waiting)
            return;
        root.rest();
        if (root.up && !root.leaving) {
            root.go();
            return;
        }
        root.drop();
        Qt.callLater(root.cover);
    }

    function cover(): void {
        if (root.locked) {
            root.go();
            return;
        }
        root.covered = 0;
        root.veil = 1;
        root.up = true;
    }

    function go(): void {
        const change = root.change;
        root.change = null;
        root.rest();
        if (change)
            change();
    }

    function rest(): void {
        root.beats = 0;
        if (clock.running)
            clock.restart();
    }

    function beat(): void {
        root.beats++;
        if (root.change !== null && root.beats >= 2)
            root.go();
        else if (root.change === null && (root.finished || root.beats >= 9))
            root.leave();
    }

    function leave(): void {
        if (!root.up || root.leaving)
            return;
        root.leaving = true;
        if (root.motion > 0)
            melt.restart();
        else
            root.drop();
    }

    function drop(): void {
        melt.stop();
        root.up = false;
        root.leaving = false;
    }

    onLockedChanged: {
        if (root.locked && root.change === null)
            root.drop();
    }

    onFinishedChanged: {
        if (clock.running && root.change === null)
            clock.restart();
    }

    Timer {
        id: clock

        interval: 350
        running: root.change !== null || root.up && !root.leaving
        repeat: true
        onTriggered: root.beat()
    }

    NumberAnimation {
        id: melt

        target: root
        property: "veil"
        from: 1
        to: 0
        duration: 300 * root.motion
        easing.type: Easing.InOutQuad
        onFinished: root.drop()
    }

    Variants {
        model: root.up ? Quickshell.screens : []

        // qmllint disable uncreatable-type
        PanelWindow {
            // qmllint enable uncreatable-type
            id: win

            required property ShellScreen modelData
            property bool taken: false // a picture that comes late would show the half-built style
            property bool shown: false

            screen: win.modelData
            color: "transparent"
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            mask: Region {}

            WlrLayershell.namespace: "muda-curtain"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            ScreencopyView {
                id: still

                anchors.fill: parent
                captureSource: win.modelData
                live: false
                opacity: win.taken ? root.veil : 0
                onHasContentChanged: win.taken = hasContent && root.change !== null
            }

            FrameAnimation {
                running: win.taken && !win.shown
                onTriggered: {
                    if (currentFrame < 3)
                        return;
                    win.shown = true;
                    root.covered += 1;
                    if (root.covered === Quickshell.screens.length && root.change)
                        root.go();
                }
            }
        }
    }
}
