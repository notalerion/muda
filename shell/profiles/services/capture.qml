pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Caelestia.Config
import Caelestia.Services
import qs.pieces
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

            running: true
            stdout: SplitParser {
                onRead: file => root.show(file, proc.area, proc.edit)
            }
            onExited: proc.destroy() // qmllint disable signal-handler-parameters
        }
    }

    // Parts that show a picture themselves and can edit it, while they can: `taken` tells them, no notification comes
    property int cardHolders: 0
    signal taken(file: string, area: rect, edit: bool)
    // A picture was saved, with or without such a part
    signal pictured

    function show(file: string, area: rect, edit: bool): void {
        root.pictured();
        if (root.cardHolders > 0)
            root.taken(file, area, edit);
        else if (edit)
            root.markUp(file);
        else
            notices.tell("Screenshot copied to clipboard and saved", "Select here to mark up and share the image", file, {
                app: "Snipping Tool",
                options: ["-h", `string:image-path:${file}`],
                buttons: [["default", "Open"]],
                pressed: () => root.markUp(file)
            });
    }

    function markUp(file: string): void {
        Quickshell.execDetached(["python3", root._snip, "open", file]);
    }

    function copyPicture(file) {
        snipProc.createObject(root, { command: ["python3", root._snip, "copy", file] });
    }

    // One that was taken elsewhere: into the folder of screenshots and the clipboard like ours, `file` itself goes
    function keepPicture(file: string): void {
        snipProc.createObject(root, { command: ["python3", root._snip, "keep", file] });
    }

    function sayNotTaken(): void {
        notices.tell("The screenshot could not be taken", "", "camera-photo", { app: "Snipping Tool" });
    }

    // points: the outline of a freeform snip inside the area, [[x, y], ...]
    function screenshotArea(x, y, w, h, edit, points) {
        const geom = formatGeometry(x, y, w, h);
        if (geom === "")
            return;
        snipProc.createObject(root, {
            area: Qt.rect(x, y, w, h),
            edit: Boolean(edit),
            command: ["python3", root._snip, "image", geom, ...(points?.length > 2 ? [JSON.stringify(points)] : [])]
        });
    }

    // Text in a picture, read on this computer by tesseract
    readonly property bool canReadText: Boolean(root.can.text)
    property bool textBusy: false
    property bool textFailed: false
    // [{ x, y, w, h, text }], places as parts 0-1 of the picture
    property var textLines: []

    HelperProcess {
        id: reader

        script: "snip.py"
    }

    function newTextFile() {
        return `${Quickshell.env("XDG_RUNTIME_DIR")}/muda-text-${Date.now()}.png`;
    }

    // The file is deleted once read
    function readText(file, x, y, w, h) {
        root.textLines = [];
        root.textFailed = false;
        root.textBusy = true;
        reader.stop();
        reader.call(["text", file, String(x), String(y), String(w), String(h)], said => {
            root.textFailed = !Array.isArray(said);
            root.textLines = root.textFailed ? [] : said;
            root.textBusy = false;
        }, null);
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

    property var can: ({})

    HelperProcess {
        id: recordHelper

        script: "record.py"
        Component.onCompleted: recordHelper.call(["can"], said => root.can = said, null)
    }

    function toRecorder(...args): void {
        Quickshell.execDetached(["python3", root._record, ...args]);
    }

    readonly property string _record: Qt.resolvedUrl("record.py").toString().replace(/^file:\/\//, "")
    // The program that records; empty when there is none
    readonly property string recorder: root.useObs ? "obs" : root.can.recorder ?? ""
    readonly property bool canPause: root.useObs || Boolean(root.can.pause)
    readonly property bool canReplay: Boolean(root.can.replay)
    readonly property bool hasObs: Boolean(root.can.obs)
    readonly property ObsService obs: obsService

    // The user's choices, kept in record.json
    readonly property bool wantsObs: kept.values.wantsObs
    readonly property bool sound: kept.values.sound
    readonly property bool mic: kept.values.mic
    readonly property bool countdown: kept.values.countdown
    // Notifications of ours are covered in recordings and shared screens
    readonly property bool hideNotifications: kept.values.hideNotifications
    readonly property bool obsThemed: kept.values.obsThemed
    readonly property bool useObs: root.wantsObs && root.hasObs

    readonly property string folder: root.styled ? `${LibConfig.recordingsDir.replace(/\/[^\/]+\/?$/, "")}/Screen recordings` : LibConfig.recordingsDir

    function set(name: string, value: var): void {
        if (!(name in kept.standards))
            return;
        kept.change({ [name]: value });
        // At once, in a recording that is running
        if ((name === "sound" || name === "mic") && Recorder.running)
            root.toRecorder("audio", name, value ? "on" : "off");
    }

    function sendCover(): void {
        Hypr.extras.message('eval require("hyprland.hidden").apply()');
    }

    readonly property var heard: [...(root.sound ? ["--sound"] : []), ...(root.mic ? ["--mic"] : [])]

    Kept {
        id: kept

        name: "record"
        folder: Paths.state
        standards: ({ wantsObs: false, sound: true, mic: false, countdown: true, hideNotifications: false, obsThemed: false })
        onSaved: root.sendCover()
        onRead: root.sendCover()
    }

    Notices {
        id: notices

        app: "Screen recorder"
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
    readonly property int recordSeconds: root.ownRecording ? Recorder.elapsed : root.obs.recording ? root.obsSeconds : 0
    readonly property string recordTime: Days.clock(root.recordSeconds)
    // What is recorded, from the countdown to the end: { target, area, screen }, null when nothing is
    property var job: null
    // Qt.rect of the whole desktop, or null for a whole screen
    readonly property var area: root.job?.area ?? null
    readonly property string recordScreen: root.job?.screen ?? ""

    // target: an area "X,Y WxH" or the name of a screen
    function jobFor(target: string): var {
        const part = target.match(/^(-?\d+),(-?\d+) (\d+)x(\d+)$/);
        if (!part)
            return { target, area: null, screen: Screens.screens.some(s => s.name === target) ? target : "" };
        const [x, y, width, height] = part.slice(1).map(Number);
        const area = Qt.rect(x, y, width, height);
        const on = Screens.screens.find(s => Snip.has(s, x + width / 2, y + height / 2));
        if (on && area == Qt.rect(on.x, on.y, on.width, on.height))
            return root.jobFor(on.name);
        return { target, area, screen: on?.name ?? Hypr.focusedMonitor?.name ?? "" };
    }

    FileView {
        id: recordAlreadyRunning

        path: root.ownRecording && !root.job ? `${Quickshell.env("XDG_RUNTIME_DIR")}/caelestia/record.json` : ""
        printErrors: false
        onLoaded: {
            try {
                const said = JSON.parse(text());
                root.job = root.jobFor(String(said.region || said.screen || ""));
            } catch (e) {
                console.warn(`[capture] record.json: ${e}`);
            }
        }
    }

    function countTime(): void {
        const o = root.obs;
        root.obsSeconds = Math.floor((o.recordedBefore + (o.paused ? 0 : Date.now() - o.recordedSince)) / 1000);
        root.streamSeconds = o.streaming ? Math.floor((Date.now() - o.streamedSince) / 1000) : 0;
    }

    property int obsSeconds: 0
    property int streamSeconds: 0

    ServiceRef {
        service: root.ownRecording ? Recorder : null
    }

    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: (root.obs.recording && !root.obs.paused) || root.obs.streaming
        onTriggered: root.countTime()
    }

    onRecordingChanged: {
        if (!root.recording)
            root.job = null;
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

    // target as for jobFor
    function startRecording(target: string): void {
        if (root.recording || root.counting > 0)
            return;
        const job = root.jobFor(target);
        root.job = root.useObs ? Object.assign(job, { area: null }) : job;
        if (root.countdown)
            root.counting = 3;
        else
            root._begin();
    }

    function cancelCountdown(): void {
        root.counting = 0;
        root.job = null;
    }

    function _begin(): void {
        if (root.useObs)
            root.obs.order("record", "");
        else
            AppRun.start(["python3", root._record, "start", root.folder, root.job.target, ...root.heard], "");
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

    // sound: also when it is switched off
    function recordArea(x, y, w, h, sound) {
        const geom = formatGeometry(x, y, w, h);
        if (sound && !root.sound)
            root.set("sound", true);
        if (geom !== "")
            root.startRecording(geom);
    }

    function stopRecording() {
        if (root.counting > 0)
            root.cancelCountdown();
        else if (root.ownRecording)
            root.toRecorder("stop");
        else if (root.obs.recording)
            root.obs.order("stop", "");
    }

    function discardRecording(): void {
        if (root.ownRecording)
            root.toRecorder("discard");
    }

    function togglePause() {
        if (root.ownRecording)
            root.toRecorder("pause");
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
            root.toRecorder("replay-stop");
        else if (root.canReplay)
            replay.running = true;
    }

    function saveReplay(): void {
        if (!root.replaying)
            return;
        if (root.useObs)
            root.obs.order("save", "");
        else
            root.toRecorder("replay-save");
    }

    Process {
        id: replay

        command: ["python3", root._record, "replay", root.folder, Hypr.focusedMonitor?.name ?? "", String(root.replaySeconds), ...root.heard]
        stdout: SplitParser {
            onRead: text => {
                try {
                    const said = JSON.parse(text);
                    if (said.saved) {
                        root.replaySaved(said.saved);
                        notices.tell("The last 30 seconds are saved", said.saved.split("/").pop(), "media-record");
                    } else {
                        root.fps = said.fps;
                    }
                } catch (e) {}
            }
        }
        onExited: root.fps = -1 // qmllint disable signal-handler-parameters
    }

    function openFolder(): void {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && exec "$2" "$1"', "sh", root.folder, `${Paths.modules}/files/open`]);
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
            out.push({ name: "OBS (live)", time: Days.clock(root.streamSeconds), stop: () => root.obs.order("stream", "") });
        if (root.replaying)
            out.push({ name: root.useObs ? "OBS (replay)" : "Last 30 seconds", time: "", stop: () => root.toggleReplay() });
        const seen = [];
        for (const node of root._shares) {
            const name = node.properties?.["application.name"] || node.description || node.nickname || node.name;
            // OBS that already says it records does not need a second line
            if (seen.includes(name) || (/^obs/i.test(name) && (root.obs.recording || root.obs.streaming)))
                continue;
            seen.push(name);
            out.push({ name: name, time: "", stop: () => root.toRecorder("portal-stop", String(node.properties?.["application.process.id"] ?? 0)) });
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
}
