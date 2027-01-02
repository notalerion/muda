pragma ComponentBehavior: Bound

import QtQuick
import QtCore
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.pieces
import qs.services
import qs.utils

Scope {
    id: root

    // A style is in use, not Caelestia as it comes
    property bool styled: false
    property var cast: null

    function formatGeometry(x, y, w, h) {
        const area = Snip.rounded(Qt.rect(x, y, w, h));
        return area.width >= 1 && area.height >= 1 ? `${area.x},${area.y} ${area.width}x${area.height}` : "";
    }

    // Answered by CaptureHost, in the look of the style: "screen", "region", "color",
    // "record" (the whole screen) and "record-region"
    signal asked(mode: string)
    // What the panel shows when it opens
    property bool startWithVideo: false

    function screenshot(mode) {
        root.asked(mode === "region" ? "region" : "screen");
    }

    readonly property string _snip: Qt.resolvedUrl("snip.py").toString().replace(/^file:\/\//, "")
    readonly property string _runApp: Quickshell.shellPath("assets/run-app.sh")

    function _snipping(args: var, more: var): void {
        snipProc.createObject(root, Object.assign({ command: ["sh", "-c", 'p=$1; s=$2; shift 2; if [ -x "$p" ]; then BLOOD_THREADS=1 exec "$p" snip "$@"; fi; exec python3 "$s" "$@"', "sh", Paths.pulse, root._snip, ...args] }, more));
    }

    component CountDown: Timer {
        property int left: 0

        signal over

        function begin(seconds: int): void {
            left = seconds;
            restart();
        }

        function drop(): void {
            left = 0;
            stop();
        }

        interval: left > 0 ? 1000 : 150
        repeat: true
        onTriggered: {
            if (left > 0) {
                left--;
                return;
            }
            over();
            stop();
        }
    }

    // Direct child of this shell so snip.py ends when the shell ends (or when something else is copied).
    Component {
        id: snipProc

        Process {
            id: proc

            property rect area
            property bool edit: false
            property bool loose: false
            property var answer: null

            function tell(kept: bool): void {
                const answer = proc.answer;
                proc.answer = null;
                answer?.(kept);
            }

            running: true
            stdout: SplitParser {
                onRead: file => {
                    proc.tell(true);
                    root.show(file, proc.area, proc.edit, proc.loose);
                }
            }
            onExited: { // qmllint disable signal-handler-parameters
                proc.tell(false);
                proc.destroy();
            }
        }
    }

    // Parts that show a picture themselves and can edit it, while they can: `taken` tells them, no notification comes
    property int cardHolders: 0
    signal taken(file: string, area: rect, edit: bool)
    // A picture was saved, with or without such a part
    signal pictured

    function show(file: string, area: rect, edit: bool, loose: bool): void {
        root.pictured();
        const screen = root.screenUnder(area);
        if (screen !== "" && root.cardHolders > 0 && !loose)
            root.taken(file, area, edit);
        else if (edit)
            root.markUp(file, screen);
        else if (loose)
            root.offer(file, screen);
        else
            notices.tell("Screenshot copied to clipboard and saved", "Open it to mark up and share the image", file, {
                app: "Snipping Tool",
                options: ["-h", `string:image-path:${file}`],
                buttons: [["default", "Open"]],
                pressed: () => root.markUp(file, screen)
            });
    }

    // Only in the clipboard: its file goes with the notice
    function offer(file: string, screen: string): void {
        let wanted = false;
        notices.tell("Screenshot copied to clipboard", "It is not kept as a file", file, {
            app: "Snipping Tool",
            options: ["-h", `string:image-path:${file}`],
            buttons: [["default", "Open"], ["save", "Save"]],
            pressed: key => {
                wanted = true;
                if (key === "save")
                    root.keepPicture(file);
                else
                    root.markUp(file, screen);
            },
            over: () => {
                if (!wanted)
                    CUtils.deleteFile(Paths.address(file));
            }
        });
    }

    signal drawingAsked(file: string, screen: string)

    function screenUnder(area: rect): string {
        return Screens.screens.find(s => area.width > 0 && Snip.has(s, area.x + area.width / 2, area.y + area.height / 2))?.name ?? "";
    }

    function isGoneAfterADay(file: string): bool {
        return file.startsWith(`${root._looseFolder}/`);
    }

    function markUp(file: string, screen: string): void {
        if (kept.values.otherEditor && root.isGoneAfterADay(file))
            root._snipping(["keep", file, root.shotsFolder, root.usualShotsFolder], { edit: true });
        else if (kept.values.otherEditor)
            Quickshell.execDetached(["sh", "-c", 'if [ -x "$1" ]; then BLOOD_THREADS=1 exec "$1" snip open "$3" "$4"; fi; exec python3 "$2" open "$3"', "sh", Paths.pulse, root._snip, file, root._runApp]);
        else
            root.drawingAsked(file, screen);
    }

    // Into the folder of screenshots and the clipboard, `file` itself goes
    function keepPicture(file: string, answer = null): void {
        root._snipping(["keep", file, root.shotsFolder, root.usualShotsFolder], { answer });
    }

    // One that was just taken elsewhere: like ours
    function takePicture(file: string): void {
        root._snipping(["keep", file, ...root._shotsGo], { loose: !root.keepShots });
    }

    function sayNotDrawn(why: string): void {
        notices.tell(why, "", "camera-photo", { app: "Snipping Tool" });
    }

    function sayNotTaken(): void {
        notices.tell("The screenshot could not be taken", "", "camera-photo", { app: "Snipping Tool" });
    }

    // The screens are frozen before a panel comes: Hyprland closes open menus for one that takes the keyboard
    readonly property var secondsToWait: [3, 5, 10]
    readonly property int waiting: pause.left
    property string waitScreen: ""
    property bool freezing: false
    readonly property bool isWaiting: pause.running || root.freezing
    // [{ name, x, y, width, height, file }] of the screens, while a panel shows them
    property var stills: []
    property bool stillsTaken: false

    signal frozen

    onIsWaitingChanged: Hypr.extras.message(`eval require("hyprland.capture_wait").${root.isWaiting ? `hold(${root.waiting})` : "drop()"}`)

    function wait(seconds: int, screen: string): void {
        if (root.isWaiting)
            return;
        root.waitScreen = screen;
        pause.begin(seconds);
    }

    function endWait(): void {
        pause.drop();
        root.freezing = false;
    }

    // For screenshotArea and copyTextArea, which delete them
    function takeStills(): var {
        root.stillsTaken = true;
        return root.stills;
    }

    function thaw(): void {
        if (!root.stillsTaken)
            root.dropStills(root.stills);
        root.stills = [];
    }

    function dropStills(stills: var): void {
        if (stills.length > 0)
            Quickshell.execDetached(["sh", "-c", 'if [ -x "$1" ]; then BLOOD_THREADS=1 exec "$1" snip thaw "$3"; fi; exec python3 "$2" thaw "$3"', "sh", Paths.pulse, root._snip, JSON.stringify(stills)]);
    }

    function _freeze(): void {
        root.freezing = true;
        const screens = Screens.screens.map(s => ({ name: s.name, x: s.x, y: s.y, width: s.width, height: s.height }));
        freezer.call(["-c", 'if [ -x "$1" ]; then BLOOD_THREADS=1 exec "$1" snip freeze "$3"; fi; exec python3 "$2" freeze "$3"', "sh", Paths.pulse, root._snip, JSON.stringify(screens)], said => {
            const stills = Array.isArray(said) ? said : [];
            if (!root.freezing)
                return root.dropStills(stills);
            root.freezing = false;
            if (stills.length === 0)
                return root.sayNotTaken();
            root.stillsTaken = false;
            root.stills = stills;
            root.frozen();
        }, null);
    }

    HelperProcess {
        id: freezer

        script: "sh"
        repeats: true
        limit: 10
    }

    CountDown {
        id: pause

        onOver: root._freeze()
    }

    function fromStills(stills: var): var {
        return stills?.length > 0 ? ["--still", JSON.stringify(stills)] : [];
    }

    // points: the outline of a freeform snip inside the area, [[x, y], ...]; stills: of takeStills
    function screenshotArea(x, y, w, h, edit, points, stills) {
        const geom = formatGeometry(x, y, w, h);
        if (geom === "")
            return;
        root._snipping(["image", geom, points?.length > 2 ? JSON.stringify(points) : "", ...root._shotsGo, ...root.fromStills(stills)], { area: Qt.rect(x, y, w, h), edit: Boolean(edit), loose: !root.keepShots });
    }

    // Of something longer than the screen, while the person scrolls it
    readonly property LongPicture longPicture: longPictureService

    function longArea(x: real, y: real, w: real, h: real, edit: bool): void {
        const area = Snip.rounded(Qt.rect(x, y, w, h)), least = longPictureService.smallest;
        if (area.width < least.width || area.height < least.height)
            notices.tell("The part is too small for a long picture", "Mark more of what you scroll", "camera-photo", { app: "Snipping Tool" });
        else
            longPictureService.ask(area, edit);
    }

    LongPicture {
        id: longPictureService

        onTaken: (file, area, edit, unsure) => root._snipping(["long", file, ...root._shotsGo, ...(unsure ? ["--unsure"] : [])], { area, edit, loose: !root.keepShots })
        onFailed: root.sayNotTaken()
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
        reader.stop();
        root.textBusy = false;
        return `${Quickshell.env("XDG_RUNTIME_DIR")}/muda-text.png`;
    }

    // Codes that were in the picture (codes.qml), with the letters that nobody has copied yet
    signal codesRead(codes: var, letters: string)
    signal codesUnread(nothing: bool)

    function hearCodes(said: var): void {
        if (said.codes?.length > 0)
            root.codesRead(said.codes, (said.lines ?? []).map(l => l.text).join("\n"));
        else if (said.reader === false)
            root.codesUnread(said.nothing);
    }

    Component {
        id: readerAtOnce

        Process {
            id: reading

            running: true
            stdout: SplitParser {
                onRead: text => root.hearCodes(JSON.parse(text))
            }
            onExited: reading.destroy() // qmllint disable signal-handler-parameters
        }
    }

    // The file is deleted once read
    function readText(file, x, y, w, h) {
        root.textLines = [];
        root.textFailed = false;
        root.textBusy = true;
        reader.call(["text", file, String(x), String(y), String(w), String(h)], said => {
            root.textFailed = !Array.isArray(said.lines);
            root.textLines = root.textFailed ? [] : said.lines;
            root.textBusy = false;
            root.hearCodes(said);
        }, null);
    }

    // Marked on the screen, read, into the clipboard; a notification says how many lines
    function copyTextArea(x, y, w, h, stills) {
        const geom = formatGeometry(x, y, w, h);
        if (geom !== "")
            readerAtOnce.createObject(root, { command: ["python3", root._snip, "copytext", geom, ...root.fromStills(stills)] });
    }

    // The same from a picture, which is deleted once read
    function copyTextOf(file) {
        readerAtOnce.createObject(root, { command: ["python3", root._snip, "copytext", file] });
    }

    function copyText(text) {
        Quickshell.clipboardText = text;
    }

    // The colour the picker took, for whoever asked for it
    signal colorPicked(colour: string)

    function colorPicker() {
        root.asked("color");
    }

    // ---- Recording: record.py for the built-in one, obs.qml for OBS ----

    property var can: ({})

    HelperProcess {
        id: recordHelper

        script: "record.py"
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

    // Where both go: what was chosen, else the usual folder. The helpers take the usual one while the chosen one cannot be used
    readonly property bool keepShots: kept.values.keepShots
    readonly property string usualShotsFolder: {
        const pictures = Paths.location(StandardPaths.PicturesLocation).replace(/\/+$/, "");
        return `${pictures === "" || pictures === Paths.home ? `${Paths.home}/Pictures` : pictures}/Screenshots`;
    }
    readonly property string shotsFolder: kept.values.shotsFolder || root.usualShotsFolder
    readonly property string _looseFolder: `${Paths.cache}/screenshots`
    readonly property var _shotsGo: root.keepShots ? [root.shotsFolder, root.usualShotsFolder] : [root._looseFolder, root._looseFolder, "--loose"]
    readonly property string folder: kept.values.filmsFolder || root.usualFolder
    readonly property string _styledFolder: `${LibConfig.recordingsDir.replace(/\/[^\/]+\/?$/, "")}/Screen recordings`
    readonly property string usualFolder: root.styled ? root._styledFolder : LibConfig.recordingsDir

    function chooseShotsFolder(): void {
        FilePick.folder(Tr.tr("Choose the folder for screenshots"), path => root.set("shotsFolder", path === root.usualShotsFolder ? "" : path));
    }

    function chooseFolder(): void {
        FilePick.folder(Tr.tr("Choose the folder for recordings"), path => root.set("filmsFolder", path === root.usualFolder ? "" : path));
    }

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
        standards: ({ wantsObs: false, sound: true, mic: false, countdown: true, hideNotifications: false, obsThemed: false, otherEditor: false, keepShots: true, shotsFolder: "", filmsFolder: "" })
        onSaved: root.sendCover()
        onRead: root.sendCover()
        onSettledChanged: {
            const folders = [root.folder, root._styledFolder, LibConfig.recordingsDir];
            recordHelper.call(["can", ...folders], said => {
                root.can = said;
                if (said.rescue)
                    root.toRecorder("rescue", ...folders);
            }, null);
        }
    }

    Notices {
        id: notices

        app: "Screen recorder"
    }

    ObsService {
        id: obsService

        installed: root.hasObs
        folder: root.folder
        usualFolder: root.usualFolder
        onSavesInstead: notices.tell("The folder for recordings cannot be used", `${root.folder} is gone, full or read only. The recording goes to ${root.usualFolder}`, "media-record")
        themed: root.obsThemed
        onThemeChosen: ok => {
            if (ok)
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
            const said = Json.read(text(), null, "record.json");
            if (said)
                root.job = root.jobFor(String(said.region || said.screen || ""));
        }
    }

    readonly property int obsSeconds: root.secondsOf(root.obs.recordedBefore + (root.obs.paused ? 0 : root.now - root.obs.recordedSince))
    readonly property int streamSeconds: root.obs.streaming ? root.secondsOf(root.now - root.obs.streamedSince) : 0
    readonly property real now: Math.max(second.date.getTime(), root.obs.recordedSince)

    function secondsOf(ms: real): int {
        return Math.max(0, Math.floor(ms / 1000));
    }

    ServiceRef {
        service: root.ownRecording ? Recorder : null
    }

    SystemClock {
        id: second

        enabled: root.obs.recording && !root.obs.paused || root.obs.streaming
        precision: SystemClock.Seconds
    }

    onRecordingChanged: {
        if (!root.recording)
            root.job = null;
    }

    function record(region) {
        root.asked(region ? "record-region" : "record");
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
        onTriggered: root.record(soon.region)
    }

    // 3, 2, 1 before it starts; 0 when nothing waits
    readonly property int counting: beginning.left

    // target as for jobFor
    function startRecording(target: string): void {
        if (root.recording || beginning.running)
            return;
        const job = root.jobFor(target);
        root.job = root.useObs ? Object.assign(job, { area: null }) : job;
        beginning.begin(root.countdown ? 3 : 0);
    }

    function cancelCountdown(): void {
        beginning.drop();
        root.job = null;
    }

    function _begin(): void {
        if (SessionManager.locked) {
            root.job = null;
            return;
        }
        if (root.useObs)
            root.obs.order("record", "");
        else
            AppRun.start(["python3", root._record, "start", root.folder, root.usualFolder, root.job.target, ...root.heard], "");
    }

    CountDown {
        id: beginning

        onOver: root._begin()
    }

    function recordArea(x, y, w, h) {
        const geom = formatGeometry(x, y, w, h);
        if (geom !== "")
            root.startRecording(geom);
    }

    function tell(what: string): void {
        if (root.ownRecording)
            root.toRecorder(what);
        else if (root.obs.recording)
            root.obs.order(what, "");
    }

    function stopRecording() {
        if (beginning.running)
            root.cancelCountdown();
        else
            root.tell("stop");
    }

    function discardRecording(): void {
        if (root.ownRecording)
            root.toRecorder("discard");
    }

    function togglePause() {
        root.tell("pause");
    }

    // The last 30 seconds. Not kept over a login: it uses the graphics card all the time
    readonly property int replaySeconds: 30
    readonly property bool replaying: root.useObs ? root.obs.replay : replay.running
    property int fps: -1
    readonly property bool behindLock: SessionManager.locked
    property bool replayReturns: false

    onBehindLockChanged: {
        if (root.behindLock && replay.running) {
            root.replayReturns = true;
            replay.running = false;
        } else {
            root.replayAgain();
        }
    }

    signal replaySaved(file: string)

    function replayAgain(): void {
        if (!root.replayReturns || root.behindLock || replay.running)
            return;
        root.replayReturns = false;
        replay.running = true;
    }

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
            root.toRecorder("replay-save", root.folder);
    }

    Process {
        id: replay

        command: ["python3", root._record, "replay", root.usualFolder, Hypr.focusedMonitor?.name ?? "", String(root.replaySeconds), ...root.heard]
        stdout: SplitParser {
            onRead: text => {
                const said = Json.read(text, root, "replay");
                if (said.saved) {
                    root.replaySaved(said.saved);
                    notices.tell("The last 30 seconds are saved", said.saved.split("/").pop(), "media-record");
                } else {
                    root.fps = said.fps;
                }
            }
        }
        onRunningChanged: {
            if (replay.running)
                return;
            root.fps = -1;
            root.replayAgain();
        }
    }

    function openFolder(): void {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$2"; [ -d "$1" ] || set -- "$2" "$2" "$3"; exec "$3" "$1"', "sh", root.folder, root.usualFolder, `${Paths.modules}/files/open`]);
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
        if (root.cast?.showing)
            out.push({ name: root.cast.name, time: "", stop: () => root.cast.end() });
        const seen = [];
        for (const node of root._shares) {
            if (root.cast?.sending && node.properties?.["application.process.binary"] === "gnome-network-displays-stream")
                continue;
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
