import QtQuick

QtObject {
    id: root

    property int batteryPercent: 100
    property bool charging: false
    property real secondsLeft: 0
    property bool hasBattery: false
    property bool hasProfiles: true
    property bool hasPerformanceProfile: false
    property string profile: "balanced"
    property bool hasSaver: true
    property bool saver: false
    property int saverBelow: 30
    // Backup power (services/Reserve.qml): this stands in for it
    property QtObject reserve: QtObject {
        property bool on: false
        property bool enabled: true
        property bool showReal: false
        property int held: 8
        property int realPercent: 100
        property bool urgent: false
        property bool ending: false
        property string panel: ""
        property string shortText: "18m"
        property string timeText: "18 min"
        property string leftText: "18 min left"

        function setEnabled(on) {
            enabled = on;
        }
        function setShowReal(on) {
            showReal = on;
        }
        function togglePanel(screen, edge) {
        }
    }
    property bool canSuspend: true
    property bool canHibernate: true
    property bool hasLid: false
    property bool awake: false
    property real awakeUntil: 0
    property var awakeReasons: awake ? [{ kind: "user", name: "", detail: "" }] : []
    property var plans: ({
        ac: { dim: 0, screenOff: 600, lock: 600, sleep: 0, hibernate: 0, powerButton: "shutdown", sleepButton: "sleep", lidClosed: "sleep" },
        battery: { dim: 180, screenOff: 300, lock: 300, sleep: 900, hibernate: 0, powerButton: "shutdown", sleepButton: "sleep", lidClosed: "sleep" }
    })

    // Asked for by hand, not because of a program
    readonly property bool awakeByHand: awake
    property string awakeProgram: ""
    // Whole minutes left, -1: no end. awakeLeft says it short: "42m", "1:05", ""
    readonly property int awakeMinutes: awakeUntil > 0 ? Math.max(0, Math.ceil((awakeUntil - Date.now()) / 60000)) : -1
    readonly property string awakeLeft: root.shortTime(root.awakeMinutes)
    // Settings. floor: ends at this battery level; programs: names that keep it awake while they run
    property bool awakeScreen: true
    property bool awakeLid: false
    property int awakeFloor: 15
    property var awakePrograms: []
    // Programs with a window, to choose from; read at holdReasons(true)
    property var openPrograms: ["blender", "firefox"]

    readonly property PowerChoices choices: PowerChoices {
        power: root
    }

    function shortTime(minutes) {
        if (minutes < 0)
            return "";
        return minutes < 60 ? `${minutes}m` : `${Math.floor(minutes / 60)}:${String(minutes % 60).padStart(2, "0")}`;
    }

    // key: screen, lid, floor or programs (names with commas)
    function setAwake(key, value) {
        root[({ screen: "awakeScreen", lid: "awakeLid", floor: "awakeFloor", programs: "awakePrograms" })[key]] = key === "programs" ? String(value).split(/[,\s]+/).filter(Boolean) : value;
    }

    // "18:30"; false when it is no time
    function keepAwakeUntil(time) {
        const parts = /^([01]?\d|2[0-3]):([0-5]\d)$/.exec(String(time).trim());
        if (!parts)
            return false;
        const end = new Date();
        end.setHours(Number(parts[1]), Number(parts[2]), 0, 0);
        if (end.getTime() <= Date.now())
            end.setDate(end.getDate() + 1);
        root.keepAwake((end.getTime() - Date.now()) / 60000);
        return true;
    }

    function setProfile(nextProfile) {
        profile = String(nextProfile ?? "balanced");
    }

    function setSaver(on) {
        root.saver = on;
    }

    function setSaverBelow(percent) {
        saverBelow = percent;
    }

    function setPlan(source, key, value) {
        const next = JSON.parse(JSON.stringify(plans));
        next[source][key] = value;
        plans = next;
    }

    function keepAwake(minutes) {
        awakeUntil = minutes > 0 ? Date.now() + minutes * 60000 : 0;
        awake = minutes >= 0;
    }

    function holdReasons(on) {}
}
