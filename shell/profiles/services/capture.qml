pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Caelestia.Config
import Caelestia.Services
import qs.services
import qs.utils

Scope {
    id: root

    // A style is in use, not Caelestia as it comes
    property bool styled: false

    function formatGeometry(x, y, w, h) {
        const rx = Math.round(Number(x));
        const ry = Math.round(Number(y));
        const rw = Math.round(Number(w));
        const rh = Math.round(Number(h));
        if (!isFinite(rx) || !isFinite(ry) || !isFinite(rw) || !isFinite(rh) || rw < 1 || rh < 1)
            return "";
        return `${rx},${ry} ${rw}x${rh}`;
    }

    // Answered by CaptureHost, in the look of the style: "screen", "region", "color",
    // "record" (the whole screen) and "record-region"
    signal asked(mode: string, sound: bool)
    // What the panel shows when it opens
    property bool startWithVideo: false
    property bool startWithSound: false

    function screenshot(mode) {
        root.asked(mode === "region" ? "region" : "screen", false);
    }

    readonly property string _snip: Qt.resolvedUrl("snip.py").toString().replace(/^file:\/\//, "")

    // Direct child of this shell so snip.py ends when the shell ends (or when something else is copied).
    Component {
        id: snipProc

        Process {
            id: proc

            property rect area
            property bool edit: false
            property bool card: false

            running: true
            stdout: SplitParser {
                onRead: file => {
                    root.pictured();
                    if (proc.card)
                        root.taken(file, proc.area, proc.edit);
                }
            }
            onExited: proc.destroy() // qmllint disable signal-handler-parameters
        }
    }

    // Parts that show a picture themselves and can edit it, while they can: `taken` tells them, no notification comes
    property int cardHolders: 0
    signal taken(file: string, area: rect, edit: bool)
    // A picture was saved, with or without such a part
    signal pictured

    function copyPicture(file) {
        snipProc.createObject(root, { command: ["python3", root._snip, "copy", file] });
    }

    // points: the outline of a freeform snip inside the area, [[x, y], ...]
    function screenshotArea(x, y, w, h, edit, points) {
        const geom = formatGeometry(x, y, w, h);
        if (geom === "")
            return;
        const card = root.cardHolders > 0;
        snipProc.createObject(root, {
            area: Qt.rect(x, y, w, h),
            edit: Boolean(edit),
            card,
            command: ["python3", root._snip, "image", geom, ...(card ? ["--card"] : []), ...(edit ? ["--edit"] : []), ...(points?.length > 2 ? ["--shape", JSON.stringify(points)] : [])]
        });
    }

    // Text in a picture, read on this computer by tesseract
    property bool canReadText: false
    property bool textBusy: false
    property bool textFailed: false
    // [{ x, y, w, h, text }], places as parts 0-1 of the picture
    property var textLines: []

    Process {
        running: true
        command: ["sh", "-c", "command -v tesseract >/dev/null && echo true"]
        stdout: StdioCollector {
            onStreamFinished: root.canReadText = text.trim() === "true"
        }
    }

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

    // Marked on the screen, read, into the clipboard; a notification says how many lines
    function copyTextArea(x, y, w, h) {
        const geom = formatGeometry(x, y, w, h);
        if (geom !== "")
            Quickshell.execDetached(["python3", root._snip, "copytext", geom]);
    }

    // The same from a picture, which is deleted once read
    function copyTextOf(file) {
        Quickshell.execDetached(["python3", root._snip, "copytext", file]);
    }

    function copyText(text) {
        Quickshell.clipboardText = text;
    }

    // The colour the picker took, for whoever asked for it
    signal colorPicked(colour: string)

    function colorPicker() {
        root.asked("color", false);
    }

    // ---- Recording: record.py for the built-in one, obs.qml for OBS ----

    readonly property string _record: Qt.resolvedUrl("record.py").toString().replace(/^file:\/\//, "")
    property var can: ({})
    // The program that records; empty when there is none
    readonly property string recorder: root.useObs ? "obs" : root.can.recorder ?? ""
    readonly property bool canPause: root.useObs || Boolean(root.can.pause)
    readonly property bool canReplay: Boolean(root.can.replay)
    readonly property bool hasObs: Boolean(root.can.obs)
    readonly property ObsService obs: obsService

    // The user's choices, kept in record.json
    property bool wantsObs: false
    property bool sound: true
    property bool mic: false
    property bool countdown: true
    // Notifications of ours are covered in recordings and shared screens
    property bool hideNotifications: false
    property bool obsThemed: false
    readonly property bool useObs: root.wantsObs && root.hasObs
    property bool _loaded: false

    readonly property string folder: root.styled ? `${LibConfig.recordingsDir.replace(/\/[^\/]+\/?$/, "")}/Screen recordings` : LibConfig.recordingsDir

    function set(name: string, value: var): void {
        if (!["wantsObs", "sound", "mic", "countdown", "hideNotifications", "obsThemed"].includes(name))
            return;
        root[name] = value;
        choices.setText(JSON.stringify({
            version: 1,
            wantsObs: root.wantsObs,
            sound: root.sound,
            mic: root.mic,
            countdown: root.countdown,
            hideNotifications: root.hideNotifications,
            obsThemed: root.obsThemed
        }, null, 2));
        // At once, in a recording that is running
        if ((name === "sound" || name === "mic") && Recorder.running)
            Quickshell.execDetached(["python3", root._record, "audio", name, value ? "on" : "off"]);
    }

    FileView {
        id: choices

        path: `${Paths.state}/record.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const kept = JSON.parse(text() || "{}");
                for (const name of ["wantsObs", "sound", "mic", "countdown", "hideNotifications", "obsThemed"]) {
                    if (typeof kept[name] === "boolean")
                        root[name] = kept[name];
                }
            } catch (e) {}
        }
    }

    Process {
        running: true
        command: ["python3", root._record, "can"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.can = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    ObsService {
        id: obsService

        installed: root.hasObs
        folder: root.folder
        themed: root.obsThemed
        onThemedChanged: {
            if (themed && !root.obsThemed)
                root.set("obsThemed", true);
        }
    }

    readonly property bool ownRecording: Recorder.running
    readonly property bool recording: root.ownRecording || root.obs.recording
    readonly property bool paused: root.ownRecording ? Recorder.paused : root.obs.paused
    property int recordSeconds: 0
    readonly property string recordTime: root.clock(root.recordSeconds)
    // The area that is recorded: Qt.rect of the whole desktop, or null for a whole screen
    property var area: null
    // The screen the recording was started on, for the strip
    property string recordScreen: ""

    function clock(seconds: int): string {
        const rest = `${Math.floor(seconds / 60) % 60}:${String(seconds % 60).padStart(2, "0")}`;
        return seconds < 3600 ? rest : `${Math.floor(seconds / 3600)}:${rest.padStart(5, "0")}`;
    }

    function countTime(): void {
        const o = root.obs;
        root.recordSeconds = root.ownRecording ? Recorder.elapsed : Math.floor((o.recordedBefore + (o.paused ? 0 : Date.now() - o.recordedSince)) / 1000);
        root.streamSeconds = o.streaming ? Math.floor((Date.now() - o.streamedSince) / 1000) : 0;
    }

    property int streamSeconds: 0

    ServiceRef {
        service: root.ownRecording ? Recorder : null
    }

    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: (root.recording && !root.paused) || root.obs.streaming
        onTriggered: root.countTime()
    }

    onRecordingChanged: {
        if (!root.recording) {
            root.area = null;
            root.recordSeconds = 0;
        }
    }

    function record(region, sound) {
        root.asked(region ? "record-region" : "record", Boolean(sound));
    }

    // Asked by a panel that closes first, and may be gone by then
    function recordSoon(region: bool): void {
        soon.region = region;
        soon.start();
    }

    Timer {
        id: soon

        property bool region: false

        interval: 300
        onTriggered: root.record(soon.region, false)
    }

    // 3, 2, 1 before it starts; 0 when nothing waits
    property int counting: 0
    property string _target: ""

    // target: an area "X,Y WxH" or the name of a screen. sound: also when it is switched off
    function startRecording(target, sound) {
        if (root.recording || root.counting > 0)
            return;
        if (sound && !root.sound)
            root.set("sound", true);
        const part = String(target).match(/^(-?\d+),(-?\d+) (\d+)x(\d+)$/);
        root.area = part && !root.useObs ? Qt.rect(Number(part[1]), Number(part[2]), Number(part[3]), Number(part[4])) : null;
        const middle = part ? { x: Number(part[1]) + Number(part[3]) / 2, y: Number(part[2]) + Number(part[4]) / 2 } : null;
        const on = Screens.screens.find(s => middle ? middle.x >= s.x && middle.x < s.x + s.width && middle.y >= s.y && middle.y < s.y + s.height : s.name === target);
        root.recordScreen = on?.name ?? Hypr.focusedMonitor?.name ?? "";
        root._target = target;
        const a = root.area;
        if (a && on && a.x === on.x && a.y === on.y && a.width === on.width && a.height === on.height) {
            root.area = null;
            root._target = on.name;
        }
        if (root.countdown)
            root.counting = 3;
        else
            root._begin();
    }

    function cancelCountdown(): void {
        root.counting = 0;
        root.area = null;
    }

    function _begin(): void {
        if (root.useObs)
            root.obs.order("record", "");
        else
            AppRun.start(["python3", root._record, "start", root.folder, root._target, ...(root.sound ? ["--sound"] : []), ...(root.mic ? ["--mic"] : [])], "");
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.counting > 0
        onTriggered: {
            root.counting--;
            // The number has to be off the screen first
            if (root.counting === 0)
                begin.start();
        }
    }

    Timer {
        id: begin

        interval: 150
        onTriggered: root._begin()
    }

    function recordArea(x, y, w, h, sound) {
        const geom = formatGeometry(x, y, w, h);
        if (geom !== "")
            root.startRecording(geom, sound);
    }

    function stopRecording() {
        if (root.counting > 0)
            root.cancelCountdown();
        else if (root.ownRecording)
            Quickshell.execDetached(["python3", root._record, "stop"]);
        else if (root.obs.recording)
            root.obs.order("stop", "");
    }

    function discardRecording(): void {
        if (root.ownRecording)
            Quickshell.execDetached(["python3", root._record, "discard"]);
    }

    function togglePause() {
        if (root.ownRecording)
            Quickshell.execDetached(["python3", root._record, "pause"]);
        else if (root.obs.recording)
            root.obs.order("pause", "");
    }

    // The last 30 seconds. Not kept over a login: it uses the graphics card all the time
    readonly property int replaySeconds: 30
    readonly property bool replaying: root.useObs ? root.obs.replay : replay.running
    property int fps: -1

    signal replaySaved(file: string)

    function toggleReplay(): void {
        if (root.useObs)
            root.obs.order("replay", "");
        else if (replay.running)
            Quickshell.execDetached(["python3", root._record, "replay-stop"]);
        else if (root.canReplay)
            replay.running = true;
    }

    function saveReplay(): void {
        if (!root.replaying)
            return;
        if (root.useObs)
            root.obs.order("save", "");
        else
            Quickshell.execDetached(["python3", root._record, "replay-save"]);
    }

    Process {
        id: replay

        command: ["python3", root._record, "replay", root.folder, Hypr.focusedMonitor?.name ?? "", String(root.replaySeconds), ...(root.sound ? ["--sound"] : []), ...(root.mic ? ["--mic"] : [])]
        stdout: SplitParser {
            onRead: text => {
                try {
                    const said = JSON.parse(text);
                    if (said.saved) {
                        root.replaySaved(said.saved);
                        Quickshell.execDetached(["notify-send", "-a", "Screen recorder", "-i", "media-record", "The last 30 seconds are saved", said.saved.split("/").pop()]);
                    } else {
                        root.fps = said.fps;
                    }
                } catch (e) {}
            }
        }
        onExited: root.fps = -1 // qmllint disable signal-handler-parameters
    }

    function openFolder(): void {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && exec "$2" "$1"', "sh", root.folder, `${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/files/open`]);
    }

    // Graphics card, while a panel shows it
    property int gpuHolders: 0
    readonly property bool hasGpu: root.gpuHolders > 0 && Gpu.type !== GpuType.None
    readonly property real gpuPercent: root.hasGpu ? Gpu.percentage : 0

    function setGpuActive(on: bool): void {
        root.gpuHolders = Math.max(0, root.gpuHolders + (on ? 1 : -1));
    }

    ServiceRef {
        service: root.gpuHolders > 0 ? Gpu : null
    }

    // ---- Who records the screen now: [{ name, time, stop() }], for the red mark in the bars ----

    // A program that shares the screen takes its picture from a PipeWire node of the portal
    readonly property var _shares: Pipewire.linkGroups.values.filter(g => g.source?.name.startsWith("xdph-streaming") && g.target).map(g => g.target)
    readonly property var marks: {
        const out = [];
        if (root.ownRecording)
            out.push({ name: "Screen recorder", time: root.recordTime, stop: () => root.stopRecording() });
        if (root.obs.recording)
            out.push({ name: "OBS", time: root.ownRecording ? "" : root.recordTime, stop: () => root.obs.order("stop", "") });
        if (root.obs.streaming)
            out.push({ name: "OBS (live)", time: root.clock(root.streamSeconds), stop: () => root.obs.order("stream", "") });
        if (root.replaying)
            out.push({ name: root.useObs ? "OBS (replay)" : "Last 30 seconds", time: "", stop: () => root.toggleReplay() });
        const seen = [];
        for (const node of root._shares) {
            const name = node.properties?.["application.name"] || node.description || node.nickname || node.name;
            // OBS that already says it records does not need a second line
            if (seen.includes(name) || (/^obs/i.test(name) && (root.obs.recording || root.obs.streaming)))
                continue;
            seen.push(name);
            out.push({ name: name, time: "", stop: () => Quickshell.execDetached(["python3", root._record, "portal-stop", String(node.properties?.["application.process.id"] ?? 0)]) });
        }
        return out;
    }
    readonly property string marksText: root.marks.map(m => m.time ? `${m.name} (${m.time})` : m.name).join(", ")

    // The mark in the bar: one is stopped at once, among several the user chooses
    signal chooseMark

    function stopMark(): void {
        if (root.marks.length === 1)
            root.marks[0].stop();
        else if (root.marks.length > 1)
            root.chooseMark();
    }

    PwObjectTracker {
        objects: root._shares
    }

    // ---- Notifications of ours, covered in every recording (Hyprland: no_screen_share) ----

    property bool _covered: false

    function coverNotifications(): void {
        if (!root.hideNotifications && !root._covered)
            return;
        root._covered = root.hideNotifications;
        Hypr.extras.message(`eval if _G._muda_cover then _G._muda_cover:set_enabled(${root.hideNotifications}) elseif ${root.hideNotifications} then _G._muda_cover = hl.layer_rule({ name = "muda-cover-notifications", match = { namespace = "^muda-((proto-)?notifications.*|fallback-notifs)$" }, no_screen_share = true }) end`);
    }

    onHideNotificationsChanged: root.coverNotifications()

    Connections {
        target: Hypr

        function onConfigReloaded(): void {
            root.coverNotifications();
        }
    }
}
