// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/recorder, where each style had its own
// The switches of the recorder panel without a look: `all[id]` has `text`, `sub`, `there`, `can`, `on` and `press`
import QtQuick
import Quickshell

Scope {
    id: root

    required property var services

    readonly property var capture: root.services.capture
    readonly property var obs: root.capture.obs
    readonly property bool obsReady: root.capture.hasObs && root.obs.connected
    readonly property bool lacksProfile: root.obsReady && !root.obs.profiles.includes("Muda")
    readonly property string obsNote: root.tr(!root.capture.hasObs ? "" : root.obs.problem !== "" ? root.obs.problem : root.obs.state === "starting" ? "OBS is starting" : root.obs.failed !== "" ? "OBS could not do that. Its own window says why" : "")
    // What came of obs.chooseTheme()
    property string themeNote: ""

    readonly property var all: ({
            replay: root.choice("Keep the last 30 seconds", root.capture.replaying, () => root.capture.toggleReplay(), { can: root.capture.useObs || root.capture.canReplay }),
            countdown: root.kept("Count down before recording", "countdown", {}),
            sound: root.kept("Record system sound", "sound", {}),
            hideNotifications: root.kept("Keep notifications out of recordings", "hideNotifications", { sub: root.tr("Their place is black in the video and in shared screens") }),
            wantsObs: root.kept("Record with OBS", "wantsObs", { there: root.capture.hasObs }),
            stream: root.choice("Stream", root.obs.streaming, () => root.obs.order("stream", ""), { there: root.obsReady }),
            camera: root.choice("Virtual camera", root.obs.camera, () => root.obs.order("camera", ""), { there: root.obsReady })
        })

    function tr(text: string): string {
        return text === "" ? "" : root.services.i18n.tr(text);
    }

    function choice(text: string, on: bool, press: var, more: var): var {
        return Object.assign({ text: root.tr(text), sub: "", there: true, can: true, on, press }, more);
    }

    function kept(text: string, key: string, more: var): var {
        return root.choice(text, root.capture[key], () => root.capture.set(key, !root.capture[key]), more);
    }

    Connections {
        target: root.obs

        function onThemeChosen(ok: bool, error: string): void {
            const said = { running: "Close OBS first, then again", first: "Start OBS once first" };
            root.themeNote = root.tr(ok ? "Done. OBS shows it at its next start" : said[error] ?? "That did not work");
        }
    }
}
