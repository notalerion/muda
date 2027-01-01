// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Skanpage, which scans, and modules/store, which installs it (scanner.py)
// A page from the scanner: one button, press(), and one sentence. The first press says what is needed, the next one installs it.
import QtQuick
import Quickshell
import Caelestia.I18n
import qs.pieces
import qs.utils

Scope {
    id: root

    // "", "asking", "installing", "finding", "none" (no scanner) or "failed"
    property string step: ""
    property real download: 0
    property var installing: ({ phase: "", progress: -1 })
    property string error: ""
    readonly property bool busy: helper.busy

    readonly property string action: root.step === "asking" ? Tr.tr("Install") : root.step === "none" || root.step === "failed" ? Tr.tr("Try again") : Tr.tr("Scan")
    readonly property string sentence: ({
            asking: root.download > 0 ? Tr.tr("Needs the program Skanpage and the drivers for scanners: %1 to download, from the Store").arg(Size.words(root.download)) : Tr.tr("Needs the program Skanpage and the drivers for scanners, from the Store"),
            installing: root.installing.phase === "password" ? Tr.tr("Waiting for the password...") : root.installing.progress >= 0 ? Tr.tr("Installing... %1 %").arg(Math.round(root.installing.progress * 100)) : Tr.tr("Installing..."),
            finding: Tr.tr("Looking for the scanner..."),
            none: Tr.tr("No scanner found. Check that it is on, that its cable was plugged in again or it is in the same network, and that Security calls this a home network"),
            failed: root.error
        })[root.step] ?? Tr.tr("Documents and photos, as a picture or PDF")

    function press(): void {
        if (root.busy)
            return;
        if (root.step === "asking")
            root.install();
        else
            helper.call(["look"], said => said.ok ? root.looked(said) : root.fail(said.error), null);
    }

    function looked(said: var): void {
        root.download = said.download;
        root.step = said.ready ? "" : "asking";
        if (said.ready)
            root.find();
    }

    function install(): void {
        root.installing = { phase: "", progress: -1 };
        root.step = "installing";
        helper.call(["install", `${Paths.modules}/../build/plugins/muda-store`], said => said.ok ? root.find() : root.fail(Tr.tr(said.error)), now => {
            if (now.phase !== undefined)
                root.installing = now;
        });
    }

    function find(): void {
        root.step = "finding";
        helper.call(["find"], said => said.ok ? root.found(said.found) : root.fail(said.error), null);
    }

    // With several of them Skanpage asks which one
    function found(scanners: var): void {
        root.step = scanners.length === 0 ? "none" : "";
        if (scanners.length > 0)
            AppRun.start(["skanpage", ...(scanners.length === 1 ? ["-d", scanners[0].device] : [])]);
    }

    function fail(why: string): void {
        root.error = why || Tr.tr("It did not work.");
        root.step = "failed";
    }

    HelperProcess {
        id: helper

        script: "scanner.py"
    }
}
