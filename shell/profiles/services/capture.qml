pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

QtObject {
    id: root

    function formatGeometry(x, y, w, h) {
        const rx = Math.round(Number(x));
        const ry = Math.round(Number(y));
        const rw = Math.round(Number(w));
        const rh = Math.round(Number(h));
        if (!isFinite(rx) || !isFinite(ry) || !isFinite(rw) || !isFinite(rh) || rw < 1 || rh < 1)
            return "";
        return `${rx},${ry} ${rw}x${rh}`;
    }

    function screenshot(mode) {
        const args = mode === "region" ? ["caelestia", "screenshot", "region", "-e"] : ["caelestia", "screenshot", "screen", "-c"];
        Quickshell.execDetached(args);
    }

    readonly property string _snip: Qt.resolvedUrl("snip.py").toString().replace(/^file:\/\//, "")

    // points: the outline of a freeform snip inside the area, [[x, y], ...]
    function screenshotArea(x, y, w, h, edit, points) {
        const geom = formatGeometry(x, y, w, h);
        if (geom === "")
            return;
        AppRun.start(["python3", root._snip, "image", geom, ...(edit ? ["--edit"] : []), ...(points?.length > 2 ? ["--shape", JSON.stringify(points)] : [])], "");
    }

    // Text in a picture, read on this computer by tesseract
    property bool canReadText: false
    property bool textBusy: false
    property bool textFailed: false
    // [{ x, y, w, h, text }], places as parts 0-1 of the picture
    property var textLines: []

    readonly property list<QtObject> _reading: [
        Process {
            running: true
            command: ["python3", root._snip, "can-read"]
            stdout: StdioCollector {
                onStreamFinished: root.canReadText = text.trim() === "true"
            }
        },
        Process {
            id: reader

            stdout: StdioCollector {
                id: readLines
            }
            onExited: code => {
                try {
                    root.textLines = code === 0 ? JSON.parse(readLines.text) : [];
                } catch (e) {
                    root.textLines = [];
                }
                root.textFailed = code !== 0;
                root.textBusy = false;
            }
        }
    ]

    function newTextFile() {
        return `${Quickshell.env("XDG_RUNTIME_DIR")}/muda-text-${Date.now()}.png`;
    }

    // The file is deleted once read
    function readText(file, x, y, w, h) {
        root.textLines = [];
        root.textFailed = false;
        root.textBusy = true;
        reader.exec(["python3", root._snip, "text", file, String(x), String(y), String(w), String(h)]);
    }

    function copyText(text) {
        Quickshell.clipboardText = text;
    }

    function record(region, sound) {
        const args = ["caelestia", "record", "toggle"];
        if (region)
            args.push("region");
        if (sound)
            args.push("-s");
        Quickshell.execDetached(args);
    }

    function recordArea(x, y, w, h, sound) {
        const geom = formatGeometry(x, y, w, h);
        if (geom === "")
            return;
        const args = ["caelestia", "record", "toggle", "region", "-g", geom];
        if (sound)
            args.push("-s");
        Quickshell.execDetached(args);
    }

    function colorPicker() {
        Quickshell.execDetached(["hyprpicker", "-a"]);
    }
}
