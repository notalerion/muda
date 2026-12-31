import QtQuick

QtObject {
    id: root

    property var levels: ({})

    signal levelChanged(screenName: string)

    function levelFor(screenName) {
        const val = levels[screenName];
        return val === undefined ? 1.0 : val;
    }

    // False when nothing can change the light of this screen
    function canSet(screenName) {
        return true;
    }

    function setLevel(screenName, v) {
        levels[screenName] = Math.max(0, Math.min(1, Number(v) || 0));
        levelChanged(String(screenName ?? ""));
    }

    function turn(screenName, d) {
        root.setLevel(screenName, Math.max(0.05, root.levelFor(screenName) + d * 0.05));
    }
}
