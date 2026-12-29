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
    property int saverBelow: 20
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

    function setProfile(nextProfile) {
        profile = String(nextProfile ?? "balanced");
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
