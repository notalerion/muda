// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/recorder, where each style had its own
// What the recorder panel can do, without a look: `all[id]` is a switch, `keys[id]` a large button (with the `icon` of Material), `links[id]`
// a word to press; each has `text`, `there`, `can`, `on` and `press`, a switch also `sub`
import QtQuick
import Quickshell

Scope {
    id: root

    required property var panel

    readonly property var services: root.panel.services
    readonly property var capture: root.services.capture
    readonly property var obs: root.capture.obs
    readonly property bool obsReady: root.capture.hasObs && root.obs.connected
    readonly property bool lacksProfile: root.obsReady && !root.obs.profiles.includes("Muda")
    readonly property string obsNote: {
        if (!root.capture.hasObs)
            return "";
        if (root.obs.problem !== "")
            return root.tr(root.obs.problem);
        if (root.obs.state === "starting")
            return root.tr("OBS is starting");
        return root.obs.failed !== "" ? root.tr("OBS could not do that. Its own window says why") : "";
    }
    // What came of obs.chooseTheme()
    property string themeNote: ""

    readonly property var all: ({
            replay: root.choice(root.tr("Keep the last 30 seconds"), root.capture.replaying, () => root.capture.toggleReplay(), { can: root.capture.useObs || root.capture.canReplay }),
            countdown: root.kept(root.tr("Count down before recording"), "countdown", {}),
            sound: root.kept(root.tr("Record system sound"), "sound", {}),
            hideNotifications: root.kept(root.tr("Keep notifications out of recordings"), "hideNotifications", { sub: root.tr("Their place is black in the video and in shared screens") }),
            wantsObs: root.kept(root.tr("Record with OBS"), "wantsObs", { there: root.capture.hasObs }),
            stream: root.choice(root.tr("Stream"), root.obs.streaming, () => root.obs.order("stream", ""), { there: root.obsReady }),
            camera: root.choice(root.tr("Virtual camera"), root.obs.camera, () => root.obs.order("camera", ""), { there: root.obsReady })
        })

    readonly property var keys: ({
            screen: root.choice(root.capture.recording ? root.tr("Stop") : root.tr("Screen"), true, () => root.capture.recording ? root.capture.stopRecording() : root.record(false), { icon: root.capture.recording ? "stop" : "screen_record", can: root.capture.recorder !== "" }),
            area: root.choice(root.tr("Area"), false, () => root.record(true), { icon: "screenshot_region", there: !root.capture.recording && !root.capture.useObs, can: root.capture.recorder !== "" }),
            pause: root.choice(root.capture.paused ? root.tr("Resume") : root.tr("Pause"), false, () => root.capture.togglePause(), { icon: root.capture.paused ? "play_arrow" : "pause", there: root.capture.recording && root.capture.canPause }),
            mic: root.kept(root.tr("Microphone"), "mic", { icon: root.capture.mic ? "mic" : "mic_off" }),
            sound: root.kept(root.tr("Sound"), "sound", { icon: root.capture.sound ? "volume_up" : "volume_off" })
        })
    readonly property var links: ({
            folder: root.choice(root.tr("Recordings"), false, () => root.leaveFor(() => root.capture.openFolder()), {}),
            obs: root.choice(root.tr("Open OBS"), false, () => root.leaveFor(() => root.obs.open()), { there: root.capture.hasObs && !root.obs.connected }),
            profile: root.choice(root.tr("Add a recording profile"), false, () => root.obs.order("setup", ""), { there: root.lacksProfile }),
            theme: root.choice(root.tr("Style colors in OBS"), false, () => root.obs.chooseTheme(), Object.assign({ there: root.capture.hasObs }, root.themeNote ? { text: root.themeNote } : {}))
        })

    function leaveFor(order: var): void {
        order();
        root.panel.close();
    }

    function record(region: bool): void {
        root.capture.recordSoon(region);
        root.panel.close();
    }

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function choice(text: string, on: bool, press: var, more: var): var {
        return Object.assign({ text, sub: "", there: true, can: true, on, press }, more);
    }

    function kept(text: string, key: string, more: var): var {
        return root.choice(text, root.capture[key], () => root.capture.set(key, !root.capture[key]), more);
    }

    Connections {
        target: root.obs

        function onThemeChosen(ok: bool, error: string): void {
            const said = { running: root.tr("Close OBS first, then again"), first: root.tr("Start OBS once first") };
            root.themeNote = ok ? root.tr("Done. OBS shows it at its next start") : said[error] ?? root.tr("That did not work");
        }
    }
}
