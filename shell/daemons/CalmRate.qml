// SPDX-License-Identifier: GPL-3.0-or-later
// New: taken out of SaverMode.qml, for a second one who wants it
import QtQuick
import Quickshell
import qs.services
import "../profiles/services/displays.js" as Screens

Scope {
    id: root

    required property bool ready
    readonly property var wanted: Object.assign({ saver: Saver.on }, ChargerSide.side === "" ? {} : { battery: ChargerSide.slow })
    property var unanswered: null
    property var refused: []

    onReadyChanged: Qt.callLater(root.follow)
    onWantedChanged: Qt.callLater(root.follow)

    function follow(): void {
        const nothingToDo = !Object.values(root.wanted).includes(true) && !Object.keys(Holds.things).some(root.isRate);
        if (root.ready && !answer.running && (root.unanswered || !nothingToDo))
            Hypr.extras.batchRequest(["j/monitors"], said => root.settle([...(said ?? [])]));
    }

    function isRate(thing: string): bool {
        return thing.startsWith("rate ");
    }

    function rateOf(m: var): string {
        return `rate ${m.name} ${m.width}x${m.height}`;
    }

    function settle(screens: var): void {
        if (answer.running)
            return;
        const rates = {};
        for (const m of screens)
            rates[root.rateOf(m)] = m.refreshRate;

        const asked = root.unanswered;
        root.unanswered = null;
        if (asked && screens.some(m => m.name === asked.screen.name) && !(Math.abs(rates[asked.thing] - asked.rate) < 1)) {
            root.refused = [...root.refused, asked.thing];
            Object.keys(root.wanted).forEach(who => Holds.give(who, asked.thing, asked.rate));
            root.setRate(asked.screen, asked.screen.refreshRate);
            return;
        }

        const holders = Object.keys(root.wanted);
        for (const who of holders.filter(who => !root.wanted[who])) {
            for (const thing of Holds.by(who).filter(root.isRate))
                rates[thing] = Holds.give(who, thing, rates[thing]) ?? rates[thing];
        }

        const panel = screens.find(m => Screens.isPanel(m.name) && !m.disabled && (m.mirrorOf ?? "none") === "none");
        const thing = panel ? root.rateOf(panel) : "";
        const calm = panel && !root.refused.includes(thing) ? Screens.calmRate(panel, Screens.modesOf(panel), Holds.own(thing, rates[thing])) : 0;
        for (const who of holders.filter(who => calm > 0 && root.wanted[who])) {
            Holds.take(who, thing, rates[thing], calm);
            rates[thing] = calm;
        }

        for (const m of screens.filter(m => Math.abs(rates[root.rateOf(m)] - m.refreshRate) >= 0.5)) {
            const rate = rates[root.rateOf(m)];
            if (m === panel && rate === calm)
                root.unanswered = { screen: m, thing, rate };
            root.setRate(m, rate);
        }
    }

    function setRate(m: var, rate: real): void {
        Hypr.extras.message(`eval require("hyprland.displays").set({ { output = ${Hypr.luaString(m.name)}, mode = ${Hypr.luaString(`${m.width}x${m.height}@${Number(rate).toFixed(3)}`)}, position = ${Hypr.luaString(`${m.x}x${m.y}`)}, scale = ${m.scale}, transform = ${m.transform} } })`);
        Hypr.roomChanged();
        answer.restart();
    }

    function answered(): void {
        answer.stop();
        root.follow();
    }

    // Hyprland is silent when it takes a wanted mode as the one it has: MonitorRuleManager.cpp, COMPARISON_FULL_MATCH
    Timer {
        id: answer

        interval: 2000
        onTriggered: root.answered()
    }

    Connections {
        target: Hypr

        function onScreensChanged(): void {
            if (answer.running)
                root.answered();
        }

        function onScreensPlaced(): void {
            root.answered();
        }
    }
}
