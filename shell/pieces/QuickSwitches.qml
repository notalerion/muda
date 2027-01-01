// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at shell/modules/utilities/cards/Toggles.qml of Caelestia, which is one with its look
// The switches of quick settings without a look: `all[id]` has `there`, `on` and `press`, and `busy` while a press has not come through. A style gives name and picture
import QtQuick
import Quickshell

Scope {
    id: root

    required property var services

    readonly property var net: root.services?.network ?? null
    readonly property var bt: root.services?.bluetooth ?? null
    readonly property var audio: root.services?.audio ?? null
    readonly property var power: root.services?.power ?? null
    readonly property var system: root.services?.system ?? null
    readonly property var capture: root.services?.capture ?? null
    readonly property var security: root.services?.security ?? null
    readonly property var hotspot: root.services?.hotspot ?? null
    readonly property var near: root.services?.near ?? null
    readonly property var notifications: root.services?.notifications ?? null
    readonly property var profile: root.services?.profile ?? null
    readonly property var rotation: root.services?.rotation ?? null
    readonly property var inputs: root.services?.inputs ?? null
    readonly property var roomLight: root.services?.roomLight ?? null

    readonly property bool wifiThere: !["service", "adapter"].includes(root.net?.wifiProblem ?? "")
    readonly property bool bluetoothThere: Boolean(root.bt?.available)
    readonly property var vpns: Array.from(root.net?.vpns ?? [])
    readonly property var vpnInUse: root.vpns.find(v => v.connected) ?? null
    readonly property var vpnMeant: root.vpnInUse ?? (root.vpns.length === 1 ? root.vpns[0] : null)
    readonly property bool recording: Boolean(root.capture?.recording) || (root.capture?.counting ?? 0) > 0

    readonly property var all: ({
            network: { there: root.wifiThere, on: root.wifiThere && Boolean(root.net?.wifiEnabled), press: root.wifiThere ? () => root.net.toggleWifi() : null },
            bluetooth: { there: root.bluetoothThere, on: root.bluetoothThere && root.bt.enabled, press: root.bluetoothThere ? () => root.bt.toggle() : null, busy: Boolean(root.bt?.busy) },
            airplane: { there: root.wifiThere || root.bluetoothThere, on: Boolean(root.net?.airplane), press: () => root.net.setAirplane(!root.net.airplane) },
            vpn: { there: true, on: root.vpnInUse !== null, press: root.vpnMeant ? () => root.net.toggleVpn(root.vpnMeant.index) : null, busy: root.vpns.some(v => v.busy) },
            hotspot: { there: Boolean(root.hotspot?.available && root.hotspot.radio), on: Boolean(root.hotspot?.on), press: root.hotspot?.leaves ? null : () => root.hotspot.setOn(!root.hotspot.on), busy: Boolean(root.hotspot?.busy) },
            near: { there: root.near !== null && !root.near.shut, on: (root.near?.visible ?? "nobody") !== "nobody", press: () => root.near.setVisible(root.near.visible === "nobody" ? "all" : "nobody") },
            security: { there: Boolean(root.security?.mode), on: !["none", "open"].includes(root.security?.level ?? "none"), press: null },
            accessibility: { there: true, on: Boolean(root.system?.magnifier || root.system?.colorFilter), press: null },
            project: { there: (root.system?.displays?.length ?? 0) > 1, on: (root.system?.displayMode ?? "extend") !== "extend", press: null },
            cast: { there: root.services?.cast !== undefined, on: Boolean(root.services?.cast?.sending), press: () => root.openCast() },
            energySaver: { there: Boolean(root.power?.hasSaver), on: Boolean(root.power?.hasSaver && root.power.saver), press: () => root.power.setSaver(!root.power.saver) },
            powerProfile: { there: Boolean(root.power?.hasProfiles), on: root.power?.profile !== "balanced", press: () => root.power.setProfile(({ "power-saver": "balanced", performance: "power-saver" })[root.power.profile] ?? (root.power.hasPerformanceProfile ? "performance" : "power-saver")) },
            idleInhibitor: { there: true, on: Boolean(root.system?.idleInhibit), press: () => root.system.toggleIdleInhibit() },
            nightLight: { there: Boolean(root.system?.hasNightLight), on: Boolean(root.system?.nightLight), press: () => root.system.setNightLight(!root.system.nightLight) },
            gameMode: { there: true, on: Boolean(root.system?.gameMode), press: () => root.system.toggleGameMode() },
            darkMode: { there: true, on: root.profile?.mode !== "light", press: () => root.profile.setMode(root.profile.mode === "light" ? "dark" : "light") },
            notifications: { there: true, on: Boolean(root.notifications?.dnd), press: () => root.notifications.toggleDnd() },
            audio: { there: true, on: !root.audio?.muted, press: () => root.audio.toggleMute() },
            mic: { there: true, on: !root.audio?.micMuted, press: () => root.audio.toggleMicMute() },
            rotation: { there: Boolean(root.rotation?.there), on: Boolean(root.rotation?.held), press: () => root.rotation.setHeld(!root.rotation.held) },
            touchScreen: { there: Boolean(root.inputs?.touchThere && !root.inputs.touchNeeded), on: Boolean(root.inputs?.touchOn), press: () => root.inputs.setTouch(!root.inputs.touchOn) },
            roomLight: { there: Boolean(root.roomLight?.there), on: Boolean(root.roomLight?.on), press: () => root.roomLight.setOn(!root.roomLight.on) },
            record: { there: String(root.capture?.recorder ?? "") !== "", on: root.recording, press: () => root.record(false) },
            screenSnip: { there: true, on: false, press: () => root.withoutPanel(() => root.capture.screenshot("region")) },
            colorPicker: { there: true, on: false, press: () => root.withoutPanel(() => root.capture.colorPicker()) }
        })

    signal leaving()

    function press(id: string): bool {
        const { press: act, busy } = root.all[id];
        if (act && !busy)
            act();
        return Boolean(act);
    }

    function record(region: bool): void {
        if (root.recording) {
            root.capture.stopRecording();
            return;
        }
        root.leaving();
        root.capture.recordSoon(region);
    }

    function openCast(): void {
        root.leaving();
        root.services.cast.asked();
    }

    property var afterwards: null

    function withoutPanel(act: var): void {
        root.leaving();
        root.afterwards = act;
        gone.restart();
    }

    Timer {
        id: gone

        interval: 250
        onTriggered: root.afterwards()
    }
}
