// SPDX-License-Identifier: GPL-3.0-or-later
// A program listens and gets nothing, because its microphone is muted or at 0: said once for each call, and in the bar while it lasts.
// New: looked at unheard.qml, OtherMicrophone.qml and Mumble, which warns only of its own mute.
// Reads who is connected and what is muted, never the sound, and opens a microphone only at a press
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Caelestia.I18n
import Caelestia.Services

Scope {
    id: root

    required property var audio
    required property var shortcuts
    required property var deviceKeys
    property bool ownRecording: false
    property var nameOf: app => app

    readonly property string talkAction: "microphone.talk"
    readonly property string talkShortcut: "hold-to-talk"
    readonly property var ownListeners: ["muda-settings", "Quickshell Peak Detect"]
    readonly property var ownRecorders: ["gpu-screen-recorder"]
    readonly property int longerThanAGlance: 2000
    readonly property int longestGapInACall: 20000
    readonly property real softest: 0.01
    readonly property real asItComes: 1

    // [{ key, app, microphones }]
    readonly property var listeners: {
        const found = {};
        for (const { link, program, microphone } of root.audio.listeners.filter(l => root.isListening(l.link)))
            found[program] = { key: program, app: root.appOf(link.target), microphones: [...(found[program]?.microphones ?? []), microphone] };
        return Object.values(found);
    }
    readonly property var unheard: root.listeners.filter(p => p.microphones.every(root.isSilent))
    readonly property string listenerKeys: root.listeners.map(p => p.key).sort().join("\n")
    readonly property string unheardKeys: root.unheard.map(p => p.key).sort().join("\n")
    readonly property string sentence: root.unheard.length === 0 ? "" : (root.unheard[0].microphones[0].muted ? Tr.tr("%1 is using your microphone, but it is muted") : Tr.tr("%1 is using your microphone, but it is turned down to 0")).arg(root.namesOf(root.unheard))

    // Keys of the programs whose call was looked at already, null until the first look
    property var known: null
    property var told: []

    function appOf(stream: var): string {
        return String(stream.properties["application.name"] ?? stream.name);
    }

    function isListening(link: var): bool {
        const stream = link.target;
        return link.state === PwLinkState.Active && stream.ready && stream.properties["pulse.corked"] !== "true" && !root.isMeter(stream) && !root.isOurs(stream);
    }

    function isMeter(stream: var): bool {
        return stream.properties["stream.monitor"] === "true";
    }

    function isOurs(stream: var): bool {
        const app = root.appOf(stream);
        const records = stream.name.startsWith("input.loopback-") || root.ownRecorders.includes(app);
        return root.ownListeners.includes(app) || (root.ownRecording && records);
    }

    function isSilent(microphone: var): bool {
        return Boolean(microphone.modelData?.ready && microphone.modelData.audio) && (microphone.muted || microphone.volume < root.softest);
    }

    function namesOf(programs: var): string {
        return [...new Set(programs.map(p => root.nameOf(p.app)))].join(", ");
    }

    function talkKey(): string {
        const shortcut = root.shortcuts.keyOf(root.talkShortcut);
        if (shortcut !== "")
            return root.shortcuts.parts(shortcut).join(" + ");
        return root.deviceKeys.keys.find(k => k.job?.do === "action" && k.job.id === root.talkAction)?.name ?? "";
    }

    function look(): void {
        const now = root.listeners.map(p => p.key);
        const begun = root.known === null ? [] : root.unheard.filter(p => !root.known.includes(p.key));
        root.known = [...new Set([...(root.known ?? []), ...now])];
        ended.restart();
        if (begun.length > 0)
            root.tell(begun);
    }

    function tell(programs: var): void {
        const microphone = programs[0].microphones[0];
        const id = microphone.id;
        const key = root.talkKey();
        notices.takeBack("silent-microphone");
        root.told = programs.map(p => p.key);
        notices.tell(microphone.muted ? Tr.tr("Your microphone is muted") : Tr.tr("Your microphone is turned down to 0"), [Tr.tr("%1 is listening to %2 and hears nothing.").arg(root.namesOf(programs)).arg(microphone.name), key === "" ? "" : Tr.tr("Hold %1 to talk.").arg(key)].filter(Boolean).join(" "), "audio-input-microphone", {
            about: "silent-microphone",
            options: ["-h", "boolean:suppress-sound:true"],
            buttons: [["on", Tr.tr("Turn on")]],
            pressed: pressed => {
                if (pressed === "on")
                    root.turnOn(id);
            }
        });
    }

    function turnOn(id: string): void {
        const microphone = root.audio.device(id);
        if (!microphone || SessionManager.locked)
            return;
        if (microphone.volume < root.softest)
            microphone.setVolume(root.asItComes);
        else if (microphone.muted)
            microphone.toggleMute();
    }

    onListenerKeysChanged: {
        soon.restart();
        if (root.unheard.length > 0 && !root.deviceKeys.ready && !root.deviceKeys.busy)
            root.deviceKeys.refresh();
    }

    onUnheardKeysChanged: {
        if (root.told.length === 0 || root.unheard.some(p => root.told.includes(p.key)))
            return;
        root.told = [];
        notices.takeBack("silent-microphone");
    }

    Component.onCompleted: soon.start()

    PwObjectTracker {
        objects: root.audio.listeners.map(l => l.link)
    }

    Notices {
        id: notices

        app: "Muda"
    }

    Timer {
        id: soon

        interval: root.longerThanAGlance
        onTriggered: root.look()
    }

    Timer {
        id: ended

        interval: root.longestGapInACall
        onTriggered: root.known = root.known.filter(key => root.listeners.some(p => p.key === key))
    }
}
