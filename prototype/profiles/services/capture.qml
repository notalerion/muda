import QtQuick

QtObject {
    id: root

    function screenshot(mode) {}
    function screenshotArea(x, y, w, h, edit, points) {}
    property int cardHolders: 0
    signal taken(file: string, area: rect, edit: bool)
    function copyPicture(file) {}
    readonly property bool canReadText: false
    readonly property bool textBusy: false
    readonly property bool textFailed: false
    readonly property var textLines: []
    function newTextFile() { return ""; }
    function readText(file, x, y, w, h) {}
    function copyTextArea(x, y, w, h) {}
    function copyText(text) {}
    signal colorPicked(colour: string)
    function colorPicker() {}
    property bool startWithVideo: false
    property bool startWithSound: false

    // Recording: pretends, so that the panels can be tried
    readonly property string recorder: root.useObs ? "obs" : "wf-recorder"
    readonly property bool canPause: true
    readonly property bool canReplay: true
    readonly property bool hasObs: true
    readonly property QtObject obs: QtObject {
        property string state: "off"
        property bool connected: root.useObs
        property bool recording: false
        property bool paused: false
        property bool streaming: false
        property bool replay: false
        property bool camera: false
        property string scene: "Screen"
        property var scenes: ["Screen", "Camera", "Pause"]
        property string profile: "Muda"
        property var profiles: ["Untitled", "Muda"]
        property string problem: ""
        property string setupResult: ""
        property string failed: ""
        signal themeChosen(ok: bool, error: string)
        function order(what, name) { if (what === "scene") scene = name; if (what === "stream") streaming = !streaming; if (what === "camera") camera = !camera; }
        function open() {}
        function chooseTheme() { themeChosen(true, ""); }
    }
    property bool wantsObs: false
    property bool sound: true
    property bool mic: false
    property bool countdown: true
    property bool hideNotifications: false
    readonly property bool useObs: root.wantsObs
    function set(name, value) { root[name] = value; }

    property bool recording: false
    property bool paused: false
    property int recordSeconds: 0
    readonly property string recordTime: root.clock(root.recordSeconds)
    property var area: null
    property string recordScreen: ""
    property int counting: 0
    function clock(seconds) { return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`; }
    function record(region, sound) { root.startRecording("", sound); }
    function recordSoon(region) { root.record(region, false); }
    function startRecording(target, sound) { root.counting = 3; }
    function recordArea(x, y, w, h, sound) { root.area = Qt.rect(x, y, w, h); root.startRecording("", sound); }
    function cancelCountdown() { root.counting = 0; root.area = null; }
    function stopRecording() { root.recording = false; root.counting = 0; root.area = null; root.recordSeconds = 0; }
    function discardRecording() { root.stopRecording(); }
    function togglePause() { root.paused = !root.paused; }
    readonly property int replaySeconds: 30
    property bool replaying: false
    property int fps: root.replaying ? 60 : -1
    signal replaySaved(file: string)
    function toggleReplay() { root.replaying = !root.replaying; }
    function saveReplay() {}
    readonly property bool hasGpu: true
    readonly property real gpuPercent: 0.22
    function setGpuActive(on) {}
    function openFolder() {}
    readonly property var marks: root.recording ? [{ name: "Screen recorder", time: root.recordTime, stop: () => root.stopRecording() }] : []
    readonly property string marksText: root.marks.map(m => `${m.name} (${m.time})`).join(", ")
    signal chooseMark
    function stopMark() { root.stopRecording(); }

    readonly property Timer ticking: Timer {
        interval: 1000
        repeat: true
        running: root.counting > 0 || (root.recording && !root.paused)
        onTriggered: {
            if (root.recording)
                root.recordSeconds++;
            else if (--root.counting === 0)
                root.recording = true;
        }
    }
}
