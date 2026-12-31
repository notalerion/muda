// SPDX-License-Identifier: GPL-3.0-or-later
// The way of a panel in and out. It starts when the first picture of the panel is on the screen, and a
// picture that comes late does not swallow a part of the way. Called again halfway it turns round there.
// The times and curves come from the style: PanelMotion.qml of each.
import QtQuick
import Caelestia.Services

Item {
    id: root

    // Place: 0 away, 1 open. Fade: the same for the opacity. Without movement only the fade runs
    property real progress: 0
    property real fade: 0
    property bool shown: false
    readonly property bool running: root.waiting || root.held || ticker.running

    required property int enterTime
    required property int exitTime
    required property int fadeTime
    required property var enterCurve
    required property var exitCurve
    property bool fadeOnly: false
    // Comes from behind the taskbar and goes back there: solid all the way, as Windows does it
    property bool solid: false

    // Under the fingers (shell/profiles/Follow.qml)
    property bool held: false
    property bool waiting: false
    property real fromProgress: 0
    property real fromFade: 0
    property real elapsed: 0
    property real length: 0

    signal closed()

    function open(): void {
        if (root.shown)
            return;
        root.shown = true;
        if (root.progress === 0 || root.fade === 0) {
            ticker.stop();
            root.progress = root.fadeOnly ? 1 : 0;
            root.fade = 0.004; // drawn, so that everything is loaded, but not seen
            root.waiting = true;
        } else {
            root.run(root.enterTime);
        }
    }

    function close(): void {
        if (!root.shown)
            return;
        root.shown = false;
        root.held = false;
        if (root.waiting || SessionManager.locked) {
            root.waiting = false;
            root.finish();
        } else {
            root.run(root.exitTime);
        }
    }

    // Between open() and settle() the hand moves it. Closed meanwhile by something else, it does not come back
    function follow(at: real): void {
        if (!root.shown)
            return;
        ticker.stop();
        root.waiting = false;
        root.held = true;
        root.progress = root.fadeOnly ? 1 : at;
        root.fade = at;
    }

    function settle(): void {
        if (!root.shown)
            return;
        root.held = false;
        root.run(root.enterTime);
    }

    // Away at once, without a word
    function reset(): void {
        ticker.stop();
        root.held = false;
        root.waiting = false;
        root.shown = false;
        root.progress = 0;
        root.fade = 0;
    }

    function run(time: int): void {
        root.waiting = false;
        root.fromProgress = root.progress;
        root.fromFade = root.fade;
        root.elapsed = 0;
        const way = root.fadeOnly ? 1 : Math.abs((root.shown ? 1 : 0) - root.progress);
        root.length = Math.max(1, (root.fadeOnly ? root.fadeTime : time) * Math.max(0.5, way));
        ticker.restart();
    }

    function finish(): void {
        ticker.stop();
        root.progress = root.shown ? 1 : 0;
        root.fade = root.progress;
        if (!root.shown)
            root.closed();
    }

    // Height of a cubic bezier from 0,0 to 1,1 at the time x
    function curve(c: var, x: real): real {
        let low = 0;
        let high = 1;
        let t = x;
        for (let i = 0; i < 14; i++) {
            const at = 3 * (1 - t) * (1 - t) * t * c[0] + 3 * (1 - t) * t * t * c[2] + t * t * t;
            if (at < x)
                low = t;
            else
                high = t;
            t = (low + high) / 2;
        }
        return 3 * (1 - t) * (1 - t) * t * c[1] + 3 * (1 - t) * t * t * c[3] + t * t * t;
    }

    function step(seconds: real): void {
        root.elapsed += Math.min(seconds, 0.034) * 1000;
        const part = Math.min(1, root.elapsed / root.length);
        if (part >= 1) {
            root.finish();
            return;
        }
        const goal = root.shown ? 1 : 0;
        if (!root.fadeOnly)
            root.progress = root.fromProgress + (goal - root.fromProgress) * root.curve(root.shown ? root.enterCurve : root.exitCurve, part);
        const fadeLength = Math.min(root.fadeTime, root.length);
        // In at the beginning, out at the end
        const seen = root.shown ? Math.min(1, root.elapsed / fadeLength) : Math.max(0, 1 - (root.length - root.elapsed) / fadeLength);
        if (root.solid && !root.fadeOnly)
            root.fade = 1;
        else
            root.fade = root.fromFade + (goal - root.fromFade) * seen;
    }

    FrameAnimation {
        id: ticker

        running: false
        onTriggered: root.step(ticker.frameTime)
    }

    Connections {
        target: root.waiting ? root.Window.window : null

        function onFrameSwapped(): void {
            if (root.waiting)
                root.run(root.enterTime);
        }
    }

    // No picture came: the screen is off or the panel is covered
    Timer {
        interval: 250
        running: root.waiting
        onTriggered: root.run(root.enterTime)
    }
}
